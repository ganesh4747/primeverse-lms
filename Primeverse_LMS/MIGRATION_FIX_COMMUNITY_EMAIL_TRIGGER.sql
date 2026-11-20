-- ==============================================================================
-- MIGRATION: Fix Community Broadcast Email Trigger to strip video/drive links
-- and only show "Video has been posted." without exposing Drive links
-- ==============================================================================

CREATE OR REPLACE FUNCTION public.handle_community_messages_insert_trigger()
RETURNS TRIGGER AS $$
DECLARE
  raw_msg text;
  clean_msg text;
  has_vid boolean := false;
  has_img boolean := false;
  prefix_msg text := '';
  final_record jsonb;
  sender_title_val text := '';
BEGIN
  raw_msg := COALESCE(NEW.message_text, '');
  
  -- Detect if video or image is present
  has_vid := (raw_msg ~* '\[VIDEO:.*?\]') OR (raw_msg ~* 'drive\.google\.com');
  has_img := (raw_msg ~* '\[IMAGE:.*?\]');

  -- Strip [VIDEO:...], [IMAGE:...], and Drive URLs from the text
  clean_msg := regexp_replace(raw_msg, '\[VIDEO:[^\]]*\]', '', 'gi');
  clean_msg := regexp_replace(clean_msg, '\[IMAGE:[^\]]*\]', '', 'gi');
  clean_msg := regexp_replace(clean_msg, 'https?://drive\.google\.com/[^\s]+', '', 'gi');
  clean_msg := trim(clean_msg);

  -- Determine the clean notification prefix
  IF has_vid AND has_img THEN
    prefix_msg := 'Video and image announcement has been posted.';
  ELSIF has_vid THEN
    prefix_msg := 'Video has been posted.';
  ELSIF has_img THEN
    prefix_msg := 'Photo announcement has been posted.';
  END IF;

  -- Combine prefix and user text
  IF prefix_msg != '' AND clean_msg != '' THEN
    clean_msg := prefix_msg || E'\n\n' || clean_msg;
  ELSIF prefix_msg != '' THEN
    clean_msg := prefix_msg;
  ELSIF clean_msg = '' THEN
    clean_msg := 'A new announcement has been posted.';
  END IF;

  -- Only Ganesh Kumar gets Founder title
  IF LOWER(COALESCE(NEW.sender_email, '')) = 'ganeshkumar934291@gmail.com' THEN
    sender_title_val := 'Founder';
  ELSE
    sender_title_val := '';
  END IF;

  final_record := row_to_json(NEW)::jsonb || jsonb_build_object(
    'message_text', clean_msg,
    'sender_title', sender_title_val
  );

  PERFORM net.http_post(
    url := 'https://www.primeverseportal.pro/api/send-broadcast',
    headers := jsonb_build_object('Content-Type', 'application/json'),
    body := json_build_object(
      'type', 'INSERT',
      'table', 'community_messages',
      'record', final_record
    )::jsonb,
    timeout_milliseconds := 30000
  );

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Re-attach trigger
DROP TRIGGER IF EXISTS "send-community-broadcast" ON public.community_messages;

CREATE TRIGGER "send-community-broadcast"
AFTER INSERT ON public.community_messages
FOR EACH ROW
EXECUTE FUNCTION public.handle_community_messages_insert_trigger();
