-- Create reposts table for repost functionality
-- This table will store reposts of reviews, discoveries, and comments

CREATE TABLE public.reposts (
    id uuid NOT NULL DEFAULT uuid_generate_v4(),
    user_id uuid NOT NULL,
    content_type text NOT NULL CHECK (content_type IN ('review', 'discovery', 'comment')),
    content_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT reposts_pkey PRIMARY KEY (id),
    CONSTRAINT reposts_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
    CONSTRAINT reposts_unique_user_content UNIQUE (user_id, content_type, content_id)
);

-- Create indexes for better performance
CREATE INDEX reposts_user_id_idx ON public.reposts(user_id);
CREATE INDEX reposts_content_type_idx ON public.reposts(content_type);
CREATE INDEX reposts_content_id_idx ON public.reposts(content_id);
CREATE INDEX reposts_created_at_idx ON public.reposts(created_at DESC);
CREATE INDEX reposts_user_content_type_idx ON public.reposts(user_id, content_type);

-- Add Row Level Security (RLS) policies for reposts
ALTER TABLE public.reposts ENABLE ROW LEVEL SECURITY;

-- Allow users to view all reposts (public data)
CREATE POLICY "Reposts are viewable by everyone." ON public.reposts
    FOR SELECT USING (true);

-- Allow users to create their own reposts
CREATE POLICY "Users can create their own reposts." ON public.reposts
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- Allow users to delete their own reposts
CREATE POLICY "Users can delete their own reposts." ON public.reposts
    FOR DELETE USING (auth.uid() = user_id);

-- Create a function to handle repost notifications
CREATE OR REPLACE FUNCTION public.create_repost_notification()
RETURNS TRIGGER AS $$
DECLARE
    content_owner_id uuid;
    reposter_profile public.profiles%ROWTYPE;
    reposter_name text;
    content_title text;
    content_type text;
BEGIN
    -- Get the reposter's profile
    SELECT * INTO reposter_profile
    FROM public.profiles
    WHERE id = NEW.user_id;
    
    reposter_name := COALESCE(reposter_profile.display_name, reposter_profile.username, 'Someone');
    
    -- Get content details based on content type
    IF NEW.content_type = 'review' THEN
        SELECT r.user_id, r.title, r.item_type
        INTO content_owner_id, content_title, content_type
        FROM public.reviews r
        WHERE r.id = NEW.content_id;
    ELSIF NEW.content_type = 'discovery' THEN
        SELECT d.user_id, d.title, 'discovery'
        INTO content_owner_id, content_title, content_type
        FROM public.discoveries d
        WHERE d.id = NEW.content_id;
    ELSIF NEW.content_type = 'comment' THEN
        -- Check if it's a review comment or discovery comment
        IF EXISTS (SELECT 1 FROM public.review_comments WHERE id = NEW.content_id) THEN
            SELECT rc.author_id, 'comment', 'review'
            INTO content_owner_id, content_title, content_type
            FROM public.review_comments rc
            WHERE rc.id = NEW.content_id;
        ELSE
            SELECT dc.author_id, 'comment', 'discovery'
            INTO content_owner_id, content_title, content_type
            FROM public.discovery_comments dc
            WHERE dc.id = NEW.content_id;
        END IF;
    END IF;
    
    -- Don't create notification if user reposted their own content
    IF content_owner_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Check if the content owner has repost notifications enabled
    IF EXISTS (
        SELECT 1 FROM public.profiles p
        WHERE p.id = content_owner_id
        AND (p.notification_settings->>'reposts')::boolean = true
    ) THEN
        -- Create notification
        INSERT INTO public.notifications (user_id, type, title, message, data)
        VALUES (
            content_owner_id,
            'repost',
            'New Repost',
            reposter_name || ' reposted your ' || content_type || (CASE WHEN content_title != 'comment' THEN ' "' || COALESCE(content_title, 'Unknown') || '"' ELSE '' END),
            jsonb_build_object(
                'content_id', NEW.content_id,
                'content_type', NEW.content_type,
                'reposter_id', NEW.user_id,
                'reposter_name', reposter_name,
                'reposter_avatar_url', reposter_profile.avatar_url,
                'content_title', content_title
            )
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create trigger for repost notifications
DROP TRIGGER IF EXISTS create_repost_notification_trigger ON public.reposts;
CREATE TRIGGER create_repost_notification_trigger
    AFTER INSERT ON public.reposts
    FOR EACH ROW
    EXECUTE FUNCTION public.create_repost_notification();

-- Grant permissions
GRANT SELECT, INSERT, DELETE ON public.reposts TO authenticated;
GRANT USAGE ON SEQUENCE public.reposts_id_seq TO authenticated;

-- Success message
SELECT 'Reposts table created successfully!' as status; 