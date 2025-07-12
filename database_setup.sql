-- SNARE DATABASE SETUP - CLEANED UP VERSION
-- Run this in your Supabase SQL Editor

-- Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. PROFILES TABLE
CREATE TABLE profiles (
  id UUID PRIMARY KEY REFERENCES auth.users,
  username TEXT UNIQUE NOT NULL,
  display_name TEXT,
  avatar_url TEXT,
  bio TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  theme_preference TEXT DEFAULT 'light',
  notification_settings JSONB DEFAULT '{"likes": true, "comments": true, "messages": true, "listening_activity": true}',
  privacy_settings JSONB DEFAULT '{"show_stats": true, "show_favorites": true, "show_listening_activity": true}',
  website_links TEXT[]
);

-- Add Row Level Security (RLS) policies for profiles
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

-- Allow users to read all profiles
CREATE POLICY "Profiles are viewable by everyone." ON profiles
  FOR SELECT USING (true);

-- Allow users to update only their own profile
CREATE POLICY "Users can update their own profile." ON profiles
  FOR UPDATE USING (auth.uid() = id);

-- Allow users to insert their own profile
CREATE POLICY "Users can insert their own profile." ON profiles
  FOR INSERT USING (auth.uid() = id);

-- 2. MUSIC PLATFORMS TABLE
CREATE TABLE music_platforms (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT UNIQUE NOT NULL,
  icon_url TEXT,
  api_identifier TEXT UNIQUE NOT NULL,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Insert default platforms
INSERT INTO music_platforms (name, api_identifier, icon_url) 
VALUES 
('Apple Music', 'apple_music', 'https://example.com/icons/apple_music.png'),
('Spotify', 'spotify', 'https://example.com/icons/spotify.png');

-- Add Row Level Security (RLS) policies for music_platforms
ALTER TABLE music_platforms ENABLE ROW LEVEL SECURITY;

-- Allow anyone to view platforms
CREATE POLICY "Music platforms are viewable by everyone." ON music_platforms
  FOR SELECT USING (true);

-- 3. PLATFORM CONNECTIONS TABLE
CREATE TABLE platform_connections (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  platform_id UUID NOT NULL REFERENCES music_platforms(id) ON DELETE CASCADE,
  access_token TEXT,
  refresh_token TEXT,
  token_expires_at TIMESTAMP WITH TIME ZONE,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(user_id, platform_id)
);

-- Create index for faster querying
CREATE INDEX platform_connections_user_id_idx ON platform_connections(user_id);

-- Add Row Level Security (RLS) policies for platform_connections
ALTER TABLE platform_connections ENABLE ROW LEVEL SECURITY;

-- Allow users to view only their own platform connections
CREATE POLICY "Users can view their own platform connections." ON platform_connections
  FOR SELECT USING (auth.uid() = user_id);

-- Allow users to create/update only their own platform connections
CREATE POLICY "Users can manage their own platform connections." ON platform_connections
  FOR ALL USING (auth.uid() = user_id);

-- 4. SONGS TABLE
CREATE TABLE songs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  title TEXT NOT NULL,
  artist TEXT NOT NULL,
  album TEXT NOT NULL,
  album_art_url TEXT NOT NULL,
  duration DOUBLE PRECISION NOT NULL,
  genre TEXT,
  release_date TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  spotify_id TEXT UNIQUE,
  apple_music_id TEXT UNIQUE,
  preview_url TEXT,
  external_urls JSONB
);

-- Create indexes for platform IDs
CREATE INDEX songs_apple_music_id_idx ON songs(apple_music_id) WHERE apple_music_id IS NOT NULL;
CREATE INDEX songs_spotify_id_idx ON songs(spotify_id) WHERE spotify_id IS NOT NULL;

-- Add Row Level Security (RLS) policies for songs
ALTER TABLE songs ENABLE ROW LEVEL SECURITY;

-- Allow anyone to view songs
CREATE POLICY "Songs are viewable by everyone." ON songs
  FOR SELECT USING (true);

-- Allow service role or admin to insert songs (when importing from music platforms)
CREATE POLICY "Service role can add songs." ON songs
  FOR INSERT USING (auth.role() = 'service_role');

-- 5. LISTENING HISTORY TABLE
CREATE TABLE listening_history (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  song_id UUID NOT NULL REFERENCES songs(id) ON DELETE CASCADE,
  platform_id UUID NOT NULL REFERENCES music_platforms(id),
  timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  duration_seconds INTEGER,
  imported_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  source TEXT NOT NULL CHECK (source IN ('manual', 'import', 'realtime')),
  external_reference TEXT,
  album TEXT,
  artist TEXT
);

-- Create index for faster querying by user
CREATE INDEX listening_history_user_id_idx ON listening_history(user_id);

-- Create index for faster querying by song
CREATE INDEX listening_history_song_id_idx ON listening_history(song_id);

-- Create index for timestamp queries
CREATE INDEX listening_history_timestamp_idx ON listening_history(timestamp);

-- Add Row Level Security (RLS) policies for listening_history
ALTER TABLE listening_history ENABLE ROW LEVEL SECURITY;

-- Allow users to read all listening history
CREATE POLICY "Listening history is viewable by everyone." ON listening_history
  FOR SELECT USING (true);

-- Allow users to insert only their own listening history
CREATE POLICY "Users can insert their own listening history." ON listening_history
  FOR INSERT USING (auth.uid() = user_id);

-- 6. USER FAVORITES TABLE (UNIFIED)
CREATE TABLE reviews (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  item_type TEXT NOT NULL CHECK (item_type IN ('album', 'artist', 'song')),
  item_id TEXT NOT NULL,
  display_order INTEGER NOT NULL DEFAULT 0,
  review TEXT,
  rating INTEGER CHECK (rating >= 1 AND rating <= 5),
  title TEXT,
  artist TEXT,
  album TEXT,
  item_metadata TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(user_id, item_type, item_id)
);

-- Create indexes for faster querying
CREATE INDEX reviews_user_id_idx ON reviews(user_id);
CREATE INDEX reviews_item_type_idx ON reviews(item_type);
CREATE INDEX reviews_user_item_idx ON reviews(user_id, item_type);
CREATE INDEX reviews_created_at_idx ON reviews(created_at DESC);

-- Add Row Level Security (RLS) policies for reviews
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;

-- Create policies
CREATE POLICY "Reviews are viewable by everyone." ON reviews
  FOR SELECT USING (true);

-- Allow users to manage only their own reviews
CREATE POLICY "Users can manage their own reviews." ON reviews
  FOR ALL USING (auth.uid() = user_id);

-- 7. USER RELATIONSHIPS TABLE (Followers/Following)
CREATE TABLE user_relationships (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  follower_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  following_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  status TEXT NOT NULL CHECK (status IN ('pending', 'following')) DEFAULT 'pending',
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(follower_id, following_id)
);

-- Create indexes for faster querying
CREATE INDEX relationships_follower_id_idx ON user_relationships(follower_id);
CREATE INDEX relationships_following_id_idx ON user_relationships(following_id);

-- Add Row Level Security (RLS) policies for user_relationships
ALTER TABLE user_relationships ENABLE ROW LEVEL SECURITY;

-- Users can see all relationships. This is public data (who follows whom).
CREATE POLICY "Relationships are public." ON user_relationships
  FOR SELECT USING (true);

-- Users can only follow others from their own account.
CREATE POLICY "Users can only follow from their own account." ON user_relationships
  FOR INSERT WITH CHECK (auth.uid() = follower_id);

-- Users can only unfollow if they were the original follower.
CREATE POLICY "Users can only unfollow for themselves." ON user_relationships
  FOR DELETE USING (auth.uid() = follower_id);

-- 8. DISCOVERIES TABLE
CREATE TABLE discoveries (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  item_type TEXT NOT NULL CHECK (item_type IN ('song', 'album', 'artist')),
  item_id TEXT NOT NULL,
  title TEXT,
  artist TEXT,
  album TEXT,
  message TEXT,
  metadata TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create indexes for faster querying
CREATE INDEX discoveries_user_id_idx ON discoveries(user_id);
CREATE INDEX discoveries_item_type_idx ON discoveries(item_type);
CREATE INDEX discoveries_created_at_idx ON discoveries(created_at DESC);

-- Add Row Level Security (RLS) policies for discoveries
ALTER TABLE discoveries ENABLE ROW LEVEL SECURITY;

-- Allow users to view all discoveries (public data)
CREATE POLICY "Discoveries are viewable by everyone." ON discoveries
  FOR SELECT USING (true);

-- Allow users to create their own discoveries
CREATE POLICY "Users can create their own discoveries." ON discoveries
  FOR INSERT USING (auth.uid() = user_id);

-- Allow users to delete their own discoveries
CREATE POLICY "Users can delete their own discoveries." ON discoveries
  FOR DELETE USING (auth.uid() = user_id);

-- 9. CONVERSATIONS TABLE
CREATE TABLE conversations (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  participant_ids UUID[] NOT NULL,
  last_message_id UUID,
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create a GIN index for the array of participant_ids 
CREATE INDEX conversations_participant_ids_idx ON conversations USING GIN (participant_ids);

-- Add Row Level Security (RLS) policies for conversations
ALTER TABLE conversations ENABLE ROW LEVEL SECURITY;

-- Allow users to view conversations they're part of
CREATE POLICY "Users can view their conversations." ON conversations
  FOR SELECT USING (auth.uid() = ANY(participant_ids));

-- Allow users to create conversations including themselves
CREATE POLICY "Users can create conversations including themselves." ON conversations
  FOR INSERT USING (auth.uid() = ANY(participant_ids));

-- 10. DIRECT MESSAGES TABLE
CREATE TABLE direct_messages (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  is_read BOOLEAN DEFAULT false
);

-- Create indexes for faster querying
CREATE INDEX direct_messages_conversation_id_idx ON direct_messages(conversation_id);
CREATE INDEX direct_messages_timestamp_idx ON direct_messages(timestamp);

-- Add Row Level Security (RLS) policies for direct_messages
ALTER TABLE direct_messages ENABLE ROW LEVEL SECURITY;

-- Allow users to read messages from conversations they're part of
CREATE POLICY "Users can read messages from their conversations." ON direct_messages
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM conversations 
      WHERE conversations.id = direct_messages.conversation_id 
      AND auth.uid() = ANY(conversations.participant_ids)
    )
  );

-- Allow users to send messages to conversations they're part of
CREATE POLICY "Users can send messages to their conversations." ON direct_messages
  FOR INSERT USING (
    auth.uid() = sender_id
    AND EXISTS (
      SELECT 1 FROM conversations 
      WHERE conversations.id = direct_messages.conversation_id 
      AND auth.uid() = ANY(conversations.participant_ids)
    )
  );

-- FUNCTIONS AND TRIGGERS

-- Update Last Message ID Function
CREATE OR REPLACE FUNCTION update_last_message_id()
RETURNS TRIGGER AS $$
BEGIN
  UPDATE conversations
  SET 
    last_message_id = NEW.id,
    updated_at = NOW()
  WHERE id = NEW.conversation_id;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create trigger for updating conversation last message
CREATE TRIGGER update_conversation_last_message
AFTER INSERT ON direct_messages
FOR EACH ROW
EXECUTE FUNCTION update_last_message_id();

-- Update Token Expiry Function
CREATE OR REPLACE FUNCTION update_platform_connection_timestamp()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create trigger for updating platform connection timestamp
CREATE TRIGGER update_platform_connection_timestamp_trigger
BEFORE UPDATE ON platform_connections
FOR EACH ROW
EXECUTE FUNCTION update_platform_connection_timestamp();

-- Enable Realtime for key tables
-- Note: You'll need to enable these in the Supabase dashboard under Database > Replication
-- Enable realtime for: listening_history, direct_messages, friends, reviews

-- Create a function to handle new user profile creation
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, username, display_name, avatar_url, bio)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'username', 'user_' || substr(NEW.id::text, 1, 8)),
    NEW.raw_user_meta_data->>'display_name',
    NEW.raw_user_meta_data->>'avatar_url',
    NEW.raw_user_meta_data->>'bio'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create trigger for new user profile creation
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- Grant necessary permissions
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA public TO anon, authenticated;

-- Set up storage for profile images
-- Note: You'll need to create a storage bucket called 'profile-images' in the Supabase dashboard
-- Go to Storage > Create a new bucket called 'profile-images' with public access

-- Insert some sample data for testing (optional)
INSERT INTO music_platforms (name, api_identifier, icon_url) 
VALUES 
('Apple Music', 'apple_music', 'https://example.com/icons/apple_music.png'),
('Spotify', 'spotify', 'https://example.com/icons/spotify.png')
ON CONFLICT (api_identifier) DO NOTHING;

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS profiles_username_idx ON profiles(username);
CREATE INDEX IF NOT EXISTS songs_title_artist_idx ON songs(title, artist);
CREATE INDEX IF NOT EXISTS listening_history_user_timestamp_idx ON listening_history(user_id, timestamp DESC);

-- Add comments for documentation
COMMENT ON TABLE profiles IS 'User profile information linked to Supabase Auth';
COMMENT ON TABLE music_platforms IS 'Available music platforms for integration';
COMMENT ON TABLE platform_connections IS 'User connections to music platforms with auth tokens';
COMMENT ON TABLE songs IS 'Song information with platform-specific IDs';
COMMENT ON TABLE listening_history IS 'User listening activity tracking';
COMMENT ON TABLE reviews IS 'Unified reviews table for songs, albums, and artists';
COMMENT ON TABLE user_relationships IS 'User relationships (followers/following)';
COMMENT ON TABLE discoveries IS 'User discoveries shared with friends';
COMMENT ON TABLE conversations IS 'Direct message conversations between users';
COMMENT ON TABLE direct_messages IS 'Individual messages in conversations';

-- Success message
SELECT 'Snare database setup completed successfully!' as status;

-- ADDITIONAL TABLES FOR REVIEW LIKES, COMMENTS, AND NOTIFICATIONS

-- 10. REVIEW LIKES TABLE
CREATE TABLE review_likes (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  review_id UUID NOT NULL REFERENCES reviews(id) ON DELETE CASCADE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  UNIQUE(user_id, review_id)
);

-- Create indexes for faster querying
CREATE INDEX review_likes_user_id_idx ON review_likes(user_id);
CREATE INDEX review_likes_review_id_idx ON review_likes(review_id);
CREATE INDEX review_likes_created_at_idx ON review_likes(created_at DESC);

-- Add Row Level Security (RLS) policies for review_likes
ALTER TABLE review_likes ENABLE ROW LEVEL SECURITY;

-- Allow users to view all likes (public data)
CREATE POLICY "Review likes are viewable by everyone." ON review_likes
  FOR SELECT USING (true);

-- Allow users to like/unlike reviews
CREATE POLICY "Users can manage their own likes." ON review_likes
  FOR ALL USING (auth.uid() = user_id);

-- 11. REVIEW COMMENTS TABLE
CREATE TABLE review_comments (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  review_id UUID NOT NULL REFERENCES reviews(id) ON DELETE CASCADE,
  author_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create indexes for faster querying
CREATE INDEX review_comments_review_id_idx ON review_comments(review_id);
CREATE INDEX review_comments_author_id_idx ON review_comments(author_id);
CREATE INDEX review_comments_created_at_idx ON review_comments(created_at DESC);

-- Add Row Level Security (RLS) policies for review_comments
ALTER TABLE review_comments ENABLE ROW LEVEL SECURITY;

-- Allow users to view all comments (public data)
CREATE POLICY "Review comments are viewable by everyone." ON review_comments
  FOR SELECT USING (true);

-- Allow users to create comments
CREATE POLICY "Users can create comments." ON review_comments
  FOR INSERT USING (auth.uid() = author_id);

-- Allow users to update/delete their own comments
CREATE POLICY "Users can manage their own comments." ON review_comments
  FOR UPDATE USING (auth.uid() = author_id);

CREATE POLICY "Users can delete their own comments." ON review_comments
  FOR DELETE USING (auth.uid() = author_id);

-- 12. NOTIFICATIONS TABLE
CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('like', 'comment', 'follow', 'message', 'listening_activity')),
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  data JSONB, -- Additional data (e.g., review_id, comment_id, etc.)
  is_read BOOLEAN DEFAULT false,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  expires_at TIMESTAMP WITH TIME ZONE DEFAULT (NOW() + INTERVAL '30 days')
);

-- Create indexes for faster querying
CREATE INDEX notifications_user_id_idx ON notifications(user_id);
CREATE INDEX notifications_created_at_idx ON notifications(created_at DESC);
CREATE INDEX notifications_is_read_idx ON notifications(is_read);
CREATE INDEX notifications_expires_at_idx ON notifications(expires_at);

-- Add Row Level Security (RLS) policies for notifications
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- Allow users to view only their own notifications
CREATE POLICY "Users can view their own notifications." ON notifications
  FOR SELECT USING (auth.uid() = user_id);

-- Allow users to update their own notifications (mark as read)
CREATE POLICY "Users can update their own notifications." ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

-- Allow service/system to create notifications
CREATE POLICY "Service can create notifications." ON notifications
  FOR INSERT USING (true);

-- FUNCTIONS FOR NOTIFICATION TRIGGERS

-- Function to create a notification for review likes
CREATE OR REPLACE FUNCTION create_like_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_owner_id UUID;
    review_title TEXT;
    review_type TEXT;
    liker_name TEXT;
BEGIN
    -- Get the review owner and details
    SELECT r.user_id, r.title, r.item_type
    INTO review_owner_id, review_title, review_type
    FROM reviews r
    WHERE r.id = NEW.review_id::UUID;
    
    -- Get the liker's name
    SELECT COALESCE(p.display_name, p.username)
    INTO liker_name
    FROM profiles p
    WHERE p.id = NEW.user_id::UUID;
    
    -- Don't create notification if user liked their own review
    IF review_owner_id = NEW.user_id::UUID THEN
        RETURN NEW;
    END IF;
    
    -- Check if the review owner has likes notifications enabled
    IF EXISTS (
        SELECT 1 FROM profiles p
        WHERE p.id = review_owner_id
        AND (p.notification_settings->>'likes')::boolean = true
    ) THEN
        -- Create notification
        INSERT INTO notifications (user_id, type, title, message, data)
        VALUES (
            review_owner_id,
            'like',
            'New Like',
            liker_name || ' liked your ' || review_type || ' review of "' || COALESCE(review_title, 'Unknown') || '"',
            jsonb_build_object(
                'review_id', NEW.review_id,
                'liker_id', NEW.user_id,
                'liker_name', liker_name,
                'review_title', review_title,
                'review_type', review_type
            )
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to create a notification for review comments
CREATE OR REPLACE FUNCTION create_comment_notification()
RETURNS TRIGGER AS $$
DECLARE
    review_owner_id UUID;
    review_title TEXT;
    review_type TEXT;
    commenter_name TEXT;
BEGIN
    -- Get the review owner and details
    SELECT r.user_id, r.title, r.item_type
    INTO review_owner_id, review_title, review_type
    FROM reviews r
    WHERE r.id = NEW.review_id::UUID;
    
    -- Get the commenter's name
    SELECT COALESCE(p.display_name, p.username)
    INTO commenter_name
    FROM profiles p
    WHERE p.id = NEW.author_id;
    
    -- Don't create notification if user commented on their own review
    IF review_owner_id = NEW.author_id THEN
        RETURN NEW;
    END IF;
    
    -- Check if the review owner has comment notifications enabled
    IF EXISTS (
        SELECT 1 FROM profiles p
        WHERE p.id = review_owner_id
        AND (p.notification_settings->>'comments')::boolean = true
    ) THEN
        -- Create notification
        INSERT INTO notifications (user_id, type, title, message, data)
        VALUES (
            review_owner_id,
            'comment',
            'New Comment',
            commenter_name || ' commented on your ' || review_type || ' review of "' || COALESCE(review_title, 'Unknown') || '"',
            jsonb_build_object(
                'review_id', NEW.review_id,
                'comment_id', NEW.id,
                'commenter_id', NEW.author_id,
                'commenter_name', commenter_name,
                'review_title', review_title,
                'review_type', review_type,
                'comment_content', LEFT(NEW.content, 100)
            )
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to create a notification for follow requests
CREATE OR REPLACE FUNCTION create_follow_request_notification()
RETURNS TRIGGER AS $$
DECLARE
    follower_name TEXT;
BEGIN
    -- Only notify for pending follow requests
    IF NEW.status = 'pending' THEN
        -- Get the follower's display name or username
        SELECT COALESCE(p.display_name, p.username)
        INTO follower_name
        FROM profiles p
        WHERE p.id = NEW.follower_id;

        -- Check if the target user has follow notifications enabled (optional, or always send)
        -- For now, always send

        -- Create notification
        INSERT INTO notifications (user_id, type, title, message, data)
        VALUES (
            NEW.following_id,
            'follow',
            'New Follow Request',
            follower_name || ' requested to follow you.',
            jsonb_build_object(
                'follower_id', NEW.follower_id,
                'follower_name', follower_name
            )
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to clean up expired notifications
CREATE OR REPLACE FUNCTION cleanup_expired_notifications()
RETURNS void AS $$
BEGIN
    DELETE FROM notifications
    WHERE expires_at < NOW();
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- CREATE TRIGGERS

-- Trigger for like notifications
CREATE TRIGGER create_like_notification_trigger
    AFTER INSERT ON review_likes
    FOR EACH ROW
    EXECUTE FUNCTION create_like_notification();

-- Trigger for comment notifications
CREATE TRIGGER create_comment_notification_trigger
    AFTER INSERT ON review_comments
    FOR EACH ROW
    EXECUTE FUNCTION create_comment_notification();

-- Trigger for follow request notifications
CREATE TRIGGER create_follow_request_notification_trigger
    AFTER INSERT ON user_relationships
    FOR EACH ROW
    EXECUTE FUNCTION create_follow_request_notification();

-- Trigger to update updated_at on review_comments
CREATE OR REPLACE FUNCTION update_review_comment_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_review_comment_timestamp_trigger
    BEFORE UPDATE ON review_comments
    FOR EACH ROW
    EXECUTE FUNCTION update_review_comment_timestamp();

-- GRANT PERMISSIONS
GRANT ALL ON review_likes TO authenticated, anon;
GRANT ALL ON review_comments TO authenticated, anon;
GRANT ALL ON notifications TO authenticated, anon;

-- Enable realtime subscriptions for notifications
-- Note: You'll need to enable this in the Supabase dashboard under Database > Replication
-- Add 'notifications' to the realtime publication

-- Add comments for documentation
COMMENT ON TABLE review_likes IS 'Likes on user reviews';
COMMENT ON TABLE review_comments IS 'Comments on user reviews';
COMMENT ON TABLE notifications IS 'User notifications for likes, comments, follows, etc.';

-- Success message
SELECT 'Review likes, comments, and notifications system setup completed successfully!' as status; 