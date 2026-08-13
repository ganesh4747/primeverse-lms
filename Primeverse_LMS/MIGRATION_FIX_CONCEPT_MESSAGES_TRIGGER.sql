-- ============================================================================
-- SUPABASE MIGRATION: Re-Align Webhook Triggers for Chat & Support Messages
-- Run this script in your Supabase SQL Editor (https://supabase.com/dashboard)
-- to ensure correct routing of email notifications.
-- ============================================================================

-- 1. Enable pg_net extension if it is not already enabled
CREATE EXTENSION IF NOT EXISTS pg_net;

-- 2. Drop existing triggers to avoid duplicates
DROP TRIGGER IF EXISTS "send-community-broadcast" ON public.community_messages;
DROP TRIGGER IF EXISTS "send-admin-message-alert" ON public.concept_messages;

-- 3. Re-create Community Messages (Broadcast) trigger function
CREATE OR REPLACE FUNCTION public.handle_community_messages_insert_trigger()
RETURNS TRIGGER AS $$
BEGIN
  PERFORM net.http_post(
    url := 'https://www.primeverseportal.pro/api/send-broadcast',
    body := json_build_object(
      'type', 'INSERT',
      'table', 'community_messages',
      'record', row_to_json(NEW)
    )::jsonb
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 4. Re-create Community Messages Trigger
CREATE TRIGGER "send-community-broadcast"
AFTER INSERT ON public.community_messages
FOR EACH ROW
EXECUTE FUNCTION public.handle_community_messages_insert_trigger();

-- 5. Re-create Concept Support Messages (1:1 chat) trigger function
CREATE OR REPLACE FUNCTION public.handle_concept_messages_insert_trigger()
RETURNS TRIGGER AS $$
BEGIN
  PERFORM net.http_post(
    url := 'https://www.primeverseportal.pro/api/send-admin-alert',
    body := json_build_object(
      'type', 'INSERT',
      'table', 'concept_messages',
      'record', row_to_json(NEW)
    )::jsonb
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 6. Re-create Concept Support Messages Trigger
CREATE TRIGGER "send-admin-message-alert"
AFTER INSERT ON public.concept_messages
FOR EACH ROW
EXECUTE FUNCTION public.handle_concept_messages_insert_trigger();
