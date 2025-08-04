-- Database trigger for mention notifications
-- This trigger will send notifications when mentions are created

CREATE OR REPLACE FUNCTION handle_mention_notification()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    mentioner_profile profiles%ROWTYPE;
    content_type TEXT;
    content_id UUID;
    comment_content TEXT;
BEGIN
    -- Get the mentioner's profile
    SELECT * INTO mentioner_profile 
    FROM profiles 
    WHERE id = NEW.mentioning_user_id;
    
    -- Don't send notification if mentioning yourself
    IF NEW.mentioned_user_id = NEW.mentioning_user_id THEN
        RETURN NEW;
    END IF;
    
    -- Get content details based on content type
    IF NEW.content_type = 'review_comment' THEN
        -- Get comment details and review ID
        SELECT content, review_id INTO comment_content, content_id
        FROM review_comments 
        WHERE id = NEW.content_id;
        
        content_type := 'review';
        
    ELSIF NEW.content_type = 'discovery_comment' THEN
        -- Get comment details and discovery ID
        SELECT content, discovery_id INTO comment_content, content_id
        FROM discovery_comments 
        WHERE id = NEW.content_id;
        
        content_type := 'discovery';
        
    ELSE
        -- Unknown content type, skip notification
        RETURN NEW;
    END IF;
    
    -- Create notification for the mentioned user
    PERFORM create_unified_notification(
        p_user_id := NEW.mentioned_user_id::TEXT,
        p_type := 'mention',
        p_actor_id := NEW.mentioning_user_id,
        p_content_id := content_id,
        p_content_type := content_type,
        p_comment_id := NEW.content_id::TEXT,
        p_comment_content := comment_content
    );
    
    RETURN NEW;
END;
$$;

-- Create the trigger
DROP TRIGGER IF EXISTS trg_mention_notification ON mentions;
CREATE TRIGGER trg_mention_notification
    AFTER INSERT ON mentions
    FOR EACH ROW
    EXECUTE FUNCTION handle_mention_notification(); 