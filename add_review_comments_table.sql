-- Migration script to add review_comments table
-- Run this in your Supabase SQL Editor

-- Create review_comments table for commenting on user reviews
CREATE TABLE IF NOT EXISTS review_comments (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  review_id TEXT NOT NULL, -- References user_favorites.id (which is TEXT/String)
  author_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create indexes for better performance
CREATE INDEX IF NOT EXISTS review_comments_review_id_idx ON review_comments(review_id);
CREATE INDEX IF NOT EXISTS review_comments_author_id_idx ON review_comments(author_id);
CREATE INDEX IF NOT EXISTS review_comments_created_at_idx ON review_comments(created_at DESC);

-- Add Row Level Security (RLS) policies
ALTER TABLE review_comments ENABLE ROW LEVEL SECURITY;

-- Allow everyone to view review comments (public)
CREATE POLICY "Review comments are viewable by everyone." ON review_comments
  FOR SELECT USING (true);

-- Allow authenticated users to insert their own comments
CREATE POLICY "Users can insert their own review comments." ON review_comments
  FOR INSERT USING (auth.uid() = author_id);

-- Allow users to update/delete only their own comments
CREATE POLICY "Users can update their own review comments." ON review_comments
  FOR UPDATE USING (auth.uid() = author_id);

CREATE POLICY "Users can delete their own review comments." ON review_comments
  FOR DELETE USING (auth.uid() = author_id);

-- Add comment to document the table
COMMENT ON TABLE review_comments IS 'Comments on user reviews for songs, albums, and artists';

-- Success message
SELECT 'Review comments table created successfully!' as status; 