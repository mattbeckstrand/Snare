-- Create discovery_likes table for discovery like functionality
-- Following the same pattern as review_likes and comment_likes tables

CREATE TABLE public.discovery_likes (
  id uuid NOT NULL DEFAULT uuid_generate_v4(),
  user_id uuid NOT NULL,
  discovery_id uuid NOT NULL,
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT discovery_likes_pkey PRIMARY KEY (id),
  CONSTRAINT discovery_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
  CONSTRAINT discovery_likes_discovery_id_fkey FOREIGN KEY (discovery_id) REFERENCES public.discoveries(id) ON DELETE CASCADE,
  CONSTRAINT discovery_likes_unique_user_discovery UNIQUE (user_id, discovery_id)
);

-- Create indexes for better performance (following the same pattern as other like tables)
CREATE INDEX discovery_likes_user_id_idx ON public.discovery_likes(user_id);
CREATE INDEX discovery_likes_discovery_id_idx ON public.discovery_likes(discovery_id);
CREATE INDEX discovery_likes_created_at_idx ON public.discovery_likes(created_at DESC);

-- Add Row Level Security (RLS) policies for discovery_likes
ALTER TABLE public.discovery_likes ENABLE ROW LEVEL SECURITY;

-- Allow users to view all discovery likes (public data)
CREATE POLICY "Discovery likes are viewable by everyone." ON public.discovery_likes
  FOR SELECT USING (true);

-- Allow users to create their own discovery likes
CREATE POLICY "Users can create their own discovery likes." ON public.discovery_likes
  FOR INSERT WITH CHECK (auth.uid() = user_id);

-- Allow users to delete their own discovery likes
CREATE POLICY "Users can delete their own discovery likes." ON public.discovery_likes
  FOR DELETE USING (auth.uid() = user_id);

-- Create a function to handle discovery like notifications
CREATE OR REPLACE FUNCTION public.create_discovery_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    discovery_owner_id uuid;
    liker_profile public.profiles%ROWTYPE;
    liker_name text;
BEGIN
    -- Get the discovery owner
    SELECT user_id INTO discovery_owner_id
    FROM public.discoveries
    WHERE id = NEW.discovery_id;
    
    -- Don't create notification if user is liking their own discovery
    IF discovery_owner_id = NEW.user_id THEN
        RETURN NEW;
    END IF;
    
    -- Get the liker's profile
    SELECT * INTO liker_profile
    FROM public.profiles
    WHERE id = NEW.user_id;
    
    liker_name := COALESCE(liker_profile.display_name, liker_profile.username, 'Someone');
    
    -- Create notification
    INSERT INTO public.notifications (
        user_id,
        type,
        title,
        message,
        data,
        expires_at
    ) VALUES (
        discovery_owner_id,
        'like',
        'New Like',
        liker_name || ' liked your discovery.',
        jsonb_build_object(
            'reviewId', NEW.discovery_id,
            'likerId', NEW.user_id,
            'likerName', liker_name,
            'likerAvatarUrl', liker_profile.avatar_url,
            'reviewType', 'discovery'
        ),
        NOW() + INTERVAL '30 days'
    );
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create trigger for discovery like notifications
CREATE TRIGGER create_discovery_like_notification_trigger
    AFTER INSERT ON public.discovery_likes
    FOR EACH ROW
    EXECUTE FUNCTION public.create_discovery_like_notification();

-- Grant necessary permissions
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON public.discovery_likes TO anon, authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;

-- Success message
SELECT 'Discovery likes table created successfully!' as status; 