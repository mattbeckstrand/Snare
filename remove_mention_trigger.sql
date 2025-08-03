-- Remove the broken mention notification trigger
-- The Swift-based approach is already working for mentions (like it does for likes, comments, reposts)

-- Drop the trigger function
DROP FUNCTION IF EXISTS handle_mention_notification() CASCADE;

-- The trigger will be automatically dropped when the function is dropped
-- But we can also explicitly drop it if needed:
-- DROP TRIGGER IF EXISTS trg_mention_notification ON mentions; 