-- Migration: Create blocked_songs table for song blocking functionality
-- Run this in your Supabase SQL editor to create the required table

-- Create blocked_songs table
CREATE TABLE IF NOT EXISTS blocked_songs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    song_id UUID NOT NULL REFERENCES songs(id) ON DELETE CASCADE,
    blocked_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    -- Ensure one block per user per song
    UNIQUE(user_id, song_id)
);

-- Indexes for performance
CREATE INDEX IF NOT EXISTS idx_blocked_songs_user ON blocked_songs (user_id);
CREATE INDEX IF NOT EXISTS idx_blocked_songs_song ON blocked_songs (song_id);

-- Enable Row Level Security (RLS)
ALTER TABLE blocked_songs ENABLE ROW LEVEL SECURITY;

-- RLS Policies
-- Users can manage their own blocked songs
CREATE POLICY IF NOT EXISTS "Users can manage their own blocked songs" ON blocked_songs
    FOR ALL USING (auth.uid()::text = user_id::text);

-- Grant necessary permissions
GRANT ALL ON blocked_songs TO authenticated;
GRANT USAGE ON SCHEMA public TO authenticated;
