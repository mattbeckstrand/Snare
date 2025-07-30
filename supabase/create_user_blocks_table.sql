-- Create user_blocks table for blocking functionality
CREATE TABLE IF NOT EXISTS user_blocks (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    blocker_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    blocked_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(blocker_id, blocked_id)
);

-- Create index for efficient queries
CREATE INDEX IF NOT EXISTS idx_user_blocks_blocker_id ON user_blocks(blocker_id);
CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked_id ON user_blocks(blocked_id);
CREATE INDEX IF NOT EXISTS idx_user_blocks_created_at ON user_blocks(created_at);

-- Enable Row Level Security
ALTER TABLE user_blocks ENABLE ROW LEVEL SECURITY;

-- RLS Policies
-- Users can only see their own blocks (both as blocker and blocked)
CREATE POLICY "Users can view their own blocks" ON user_blocks
    FOR SELECT USING (
        auth.uid() = blocker_id OR auth.uid() = blocked_id
    );

-- Users can only create blocks where they are the blocker
CREATE POLICY "Users can create blocks" ON user_blocks
    FOR INSERT WITH CHECK (
        auth.uid() = blocker_id
    );

-- Users can only delete their own blocks
CREATE POLICY "Users can delete their own blocks" ON user_blocks
    FOR DELETE USING (
        auth.uid() = blocker_id
    );

-- Grant permissions to authenticated users
GRANT SELECT, INSERT, DELETE ON user_blocks TO authenticated; 