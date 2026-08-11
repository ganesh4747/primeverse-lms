-- ============================================================================
-- SUPABASE MIGRATION: Fix Lesson Progress & Auto-Unlock Alignment
-- Run this script in your Supabase SQL Editor (https://supabase.com/dashboard)
-- ============================================================================

-- 1. Stored Procedure to Auto-Unlock Daily Modules for All Active Users
-- ONLY updates current_day based on enroll_date.
-- Does NOT artificially increment modules_completed or program_progress.
CREATE OR REPLACE FUNCTION public.auto_unlock_daily_profiles()
RETURNS INTEGER AS $$
DECLARE
  updated_count INTEGER := 0;
BEGIN
  UPDATE public.profiles
  SET 
    current_day = LEAST(COALESCE(total_modules, 18), GREATEST(1, (CURRENT_DATE - (enroll_date AT TIME ZONE 'Asia/Kolkata')::date) + 1))
  WHERE 
    (status IS NULL OR status = 'active')
    AND (payment_status IN ('paid', 'free_access'))
    AND current_day < LEAST(COALESCE(total_modules, 18), GREATEST(1, (CURRENT_DATE - (enroll_date AT TIME ZONE 'Asia/Kolkata')::date) + 1));

  GET DIAGNOSTICS updated_count = ROW_COUNT;
  RETURN updated_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2. Helper Function to Sync Progression for a Single User by Email
CREATE OR REPLACE FUNCTION public.sync_user_day_progression(target_email TEXT)
RETURNS INTEGER AS $$
DECLARE
  new_day INTEGER;
BEGIN
  UPDATE public.profiles
  SET 
    current_day = LEAST(COALESCE(total_modules, 18), GREATEST(1, (CURRENT_DATE - (enroll_date AT TIME ZONE 'Asia/Kolkata')::date) + 1))
  WHERE 
    LOWER(email) = LOWER(target_email)
    AND current_day < LEAST(COALESCE(total_modules, 18), GREATEST(1, (CURRENT_DATE - (enroll_date AT TIME ZONE 'Asia/Kolkata')::date) + 1))
  RETURNING current_day INTO new_day;

  RETURN COALESCE(new_day, 0);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 3. Cleanup Query: Reset modules_completed and program_progress to 0
-- for any users who have not completed any video lessons (completed_lessons is NULL or empty string)
UPDATE public.profiles
SET 
  modules_completed = 0,
  program_progress = 0
WHERE 
  completed_lessons IS NULL OR TRIM(completed_lessons) = '';
