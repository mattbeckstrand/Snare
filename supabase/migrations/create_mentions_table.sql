-- Create mentions table to track @username mentions in comments and reviews
CREATE TABLE IF NOT EXISTS mentions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  mentioned_user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  mentioning_user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  content_type TEXT NOT NULL CHECK (content_type IN ('review_comment', 'discovery_comment', 'review')),
  content_id UUID NOT NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Add indexes for performance
CREATE INDEX IF NOT EXISTS idx_mentions_mentioned_user ON mentions(mentioned_user_id);
CREATE INDEX IF NOT EXISTS idx_mentions_mentioning_user ON mentions(mentioning_user_id);
CREATE INDEX IF NOT EXISTS idx_mentions_content ON mentions(content_type, content_id);
CREATE INDEX IF NOT EXISTS idx_mentions_created_at ON mentions(created_at);

-- Add RLS policies
ALTER TABLE mentions ENABLE ROW LEVEL SECURITY;

-- Users can see mentions where they are mentioned or they are the one mentioning
CREATE POLICY "Users can view mentions involving them" ON mentions
  FOR SELECT
  USING (
    auth.uid() = mentioned_user_id OR 
    auth.uid() = mentioning_user_id
  );

-- Users can insert mentions where they are the one mentioning
CREATE POLICY "Users can create mentions" ON mentions
  FOR INSERT
  WITH CHECK (auth.uid() = mentioning_user_id);

-- Users can delete mentions where they are the one mentioning
CREATE POLICY "Users can delete their mentions" ON mentions
  FOR DELETE
  USING (auth.uid() = mentioning_user_id);

-- Grant permissions
GRANT ALL ON mentions TO authenticated;
GRANT USAGE ON SCHEMA public TO authenticated;