-- Create table for storing device tokens for push notifications
CREATE TABLE IF NOT EXISTS user_device_tokens (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    device_token TEXT NOT NULL,
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, device_token)
);

-- Create index for faster lookups
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_user_id ON user_device_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_active ON user_device_tokens(is_active);

-- Enable Row Level Security
ALTER TABLE user_device_tokens ENABLE ROW LEVEL SECURITY;

-- Create policies
CREATE POLICY "Users can view their own device tokens" ON user_device_tokens
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own device tokens" ON user_device_tokens
    FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own device tokens" ON user_device_tokens
    FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can delete their own device tokens" ON user_device_tokens
    FOR DELETE USING (auth.uid() = user_id);

-- Create function to update the updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Create trigger to automatically update updated_at
CREATE TRIGGER update_user_device_tokens_updated_at 
    BEFORE UPDATE ON user_device_tokens 
    FOR EACH ROW 
    EXECUTE FUNCTION update_updated_at_column();

-- Create function to deactivate old tokens when a new one is added
CREATE OR REPLACE FUNCTION deactivate_old_tokens()
RETURNS TRIGGER AS $$
BEGIN
    -- Deactivate all other tokens for this user
    UPDATE user_device_tokens 
    SET is_active = false 
    WHERE user_id = NEW.user_id 
    AND device_token != NEW.device_token;
    
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Create trigger to deactivate old tokens
CREATE TRIGGER deactivate_old_device_tokens 
    BEFORE INSERT ON user_device_tokens 
    FOR EACH ROW 
    EXECUTE FUNCTION deactivate_old_tokens(); 

-- ADD DISCOVERY SHARING COLUMNS TO LISTENING_HISTORY TABLE
-- Run this in your Supabase SQL Editor

-- Add new columns for discovery sharing functionality
ALTER TABLE listening_history 
ADD COLUMN IF NOT EXISTS share_type TEXT CHECK (share_type IN ('routine', 'discovery', 'recommendation', 'favorite')) DEFAULT 'routine',
ADD COLUMN IF NOT EXISTS share_message TEXT,
ADD COLUMN IF NOT EXISTS is_promoted BOOLEAN DEFAULT false;

-- Create index for share_type queries
CREATE INDEX IF NOT EXISTS listening_history_share_type_idx ON listening_history(share_type);

-- Create index for promoted content queries
CREATE INDEX IF NOT EXISTS listening_history_is_promoted_idx ON listening_history(is_promoted);

-- Update existing records to have the default share_type
UPDATE listening_history 
SET share_type = 'routine', is_promoted = false 
WHERE share_type IS NULL;

-- Add comment to document the new columns
COMMENT ON COLUMN listening_history.share_type IS 'Type of sharing: routine (auto-tracked), discovery (just found), recommendation (you should hear), favorite (this is amazing)';
COMMENT ON COLUMN listening_history.share_message IS 'Optional message when user shares a song with friends';
COMMENT ON COLUMN listening_history.is_promoted IS 'Whether this listening record was promoted to a share by the user'; 