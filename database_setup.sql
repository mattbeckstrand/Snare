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
CREATE TABLE user_favorites (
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
CREATE INDEX user_favorites_user_id_idx ON user_favorites(user_id);
CREATE INDEX user_favorites_item_type_idx ON user_favorites(item_type);
CREATE INDEX user_favorites_user_item_idx ON user_favorites(user_id, item_type);
CREATE INDEX user_favorites_created_at_idx ON user_favorites(created_at DESC);

-- Add Row Level Security (RLS) policies for user_favorites
ALTER TABLE user_favorites ENABLE ROW LEVEL SECURITY;

-- Allow users to view all favorites (for social features)
CREATE POLICY "Favorites are viewable by everyone." ON user_favorites
  FOR SELECT USING (true);

-- Allow users to manage only their own favorites
CREATE POLICY "Users can manage their own favorites." ON user_favorites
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

-- 8. CONVERSATIONS TABLE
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

-- 9. DIRECT MESSAGES TABLE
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
-- Enable realtime for: listening_history, direct_messages, friends, user_favorites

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
COMMENT ON TABLE user_favorites IS 'Unified favorites table for songs, albums, and artists';
COMMENT ON TABLE user_relationships IS 'User relationships (followers/following)';
COMMENT ON TABLE conversations IS 'Direct message conversations between users';
COMMENT ON TABLE direct_messages IS 'Individual messages in conversations';

-- Success message
SELECT 'Snare database setup completed successfully!' as status; 