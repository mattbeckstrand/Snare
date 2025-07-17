-- Create table for user's selected playlists that can be shared with friends
CREATE TABLE IF NOT EXISTS user_playlists (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    playlist_id TEXT NOT NULL, -- The playlist ID from the music platform
    playlist_name TEXT NOT NULL,
    playlist_description TEXT,
    playlist_artwork_url TEXT,
    playlist_owner TEXT,
    platform TEXT NOT NULL, -- "spotify" or "apple_music"
    platform_playlist_id TEXT NOT NULL, -- The ID from the platform
    track_count INTEGER NOT NULL DEFAULT 0,
    is_public BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    -- Ensure a user can't add the same playlist twice
    UNIQUE(user_id, playlist_id)
);

-- Add indexes for better performance
CREATE INDEX IF NOT EXISTS idx_user_playlists_user_id ON user_playlists(user_id);
CREATE INDEX IF NOT EXISTS idx_user_playlists_platform ON user_playlists(platform);
CREATE INDEX IF NOT EXISTS idx_user_playlists_created_at ON user_playlists(created_at);

-- Add Row Level Security (RLS) policies
ALTER TABLE user_playlists ENABLE ROW LEVEL SECURITY;

-- Allow users to read all public playlists
CREATE POLICY "User playlists are viewable by everyone." ON user_playlists
    FOR SELECT USING (true);

-- Allow users to insert their own playlists
CREATE POLICY "Users can insert their own playlists." ON user_playlists
    FOR INSERT USING (auth.uid() = user_id);

-- Allow users to update their own playlists
CREATE POLICY "Users can update their own playlists." ON user_playlists
    FOR UPDATE USING (auth.uid() = user_id);

-- Allow users to delete their own playlists
CREATE POLICY "Users can delete their own playlists." ON user_playlists
    FOR DELETE USING (auth.uid() = user_id);

-- Create a function to update the updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Create trigger to automatically update updated_at
CREATE TRIGGER update_user_playlists_updated_at 
    BEFORE UPDATE ON user_playlists 
    FOR EACH ROW 
    EXECUTE FUNCTION update_updated_at_column(); 