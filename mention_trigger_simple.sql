-- Simple database trigger for mention notifications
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
    notification_id UUID;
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
    
    -- Create notification directly in the individual_notifications table
    INSERT INTO individual_notifications (
        id,
        type,
        message,
        actor_id,
        actor_display_name,
        actor_avatar_url,
        content_id,
        content_type,
        is_read,
        created_at,
        unified_data
    ) VALUES (
        gen_random_uuid(),
        'mention',
        mentioner_profile.display_name || ' mentioned you in a comment',
        NEW.mentioning_user_id,
        mentioner_profile.display_name,
        mentioner_profile.avatar_url,
        content_id,
        content_type,
        false,
        NOW(),
        jsonb_build_object(
            'commentId', NEW.content_id::text,
            'commentContent', comment_content
        )
    ) RETURNING id INTO notification_id;
    
    -- Send push notification via the edge function
    PERFORM net.http_post(
        url := 'https://your-project-ref.supabase.co/functions/v1/send-push-notification',
        headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'Authorization', 'Bearer ' || current_setting('app.settings.service_role_key')
        ),
        body := jsonb_build_object(
            'userId', NEW.mentioned_user_id::text,
            'title', 'New Mention',
            'body', mentioner_profile.display_name || ' mentioned you in a comment',
            'type', 'mention',
            'data', jsonb_build_object(
                'contentType', content_type,
                'contentId', content_id::text,
                'commentId', NEW.content_id::text,
                'mentionerName', mentioner_profile.display_name,
                'commentContent', comment_content
            )
        )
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