-- Fix Discovery Likes Table
-- This script ensures the discovery_likes table exists and has proper permissions

-- Enable UUID extension if not already enabled
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Create discovery_likes table if it doesn't exist
CREATE TABLE IF NOT EXISTS public.discovery_likes (
    id uuid NOT NULL DEFAULT uuid_generate_v4(),
    user_id uuid NOT NULL,
    discovery_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT discovery_likes_pkey PRIMARY KEY (id),
    CONSTRAINT discovery_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
    CONSTRAINT discovery_likes_discovery_id_fkey FOREIGN KEY (discovery_id) REFERENCES public.discoveries(id) ON DELETE CASCADE,
    CONSTRAINT discovery_likes_unique_user_discovery UNIQUE (user_id, discovery_id)
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS discovery_likes_user_id_idx ON public.discovery_likes(user_id);
CREATE INDEX IF NOT EXISTS discovery_likes_discovery_id_idx ON public.discovery_likes(discovery_id);
CREATE INDEX IF NOT EXISTS discovery_likes_created_at_idx ON public.discovery_likes(created_at DESC);

-- Enable RLS
ALTER TABLE public.discovery_likes ENABLE ROW LEVEL SECURITY;

-- Create policies
DROP POLICY IF EXISTS "Discovery likes are viewable by everyone." ON public.discovery_likes;
CREATE POLICY "Discovery likes are viewable by everyone." ON public.discovery_likes
    FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can create their own discovery likes." ON public.discovery_likes;
CREATE POLICY "Users can create their own discovery likes." ON public.discovery_likes
    FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own discovery likes." ON public.discovery_likes;
CREATE POLICY "Users can delete their own discovery likes." ON public.discovery_likes
    FOR DELETE USING (auth.uid() = user_id);

-- Grant permissions
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON public.discovery_likes TO anon, authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;

-- Test the setup
SELECT 'discovery_likes table setup completed successfully!' as status;

-- Check the table structure
SELECT 'Table structure:' as info;
\d discovery_likes;

-- Check row count
SELECT 'Current row count:' as info, COUNT(*) as count FROM public.discovery_likes; 