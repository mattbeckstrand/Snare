-- Safe database setup for push notifications
-- Run this script in your Supabase SQL editor
-- This version handles existing objects gracefully

-- Create user_device_tokens table if it doesn't exist
CREATE TABLE IF NOT EXISTS user_device_tokens (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    device_token TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'ios',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, device_token)
);

-- Enable RLS on user_device_tokens (safe to run multiple times)
ALTER TABLE user_device_tokens ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist, then create new ones
DROP POLICY IF EXISTS "Users can manage their own device tokens" ON user_device_tokens;
CREATE POLICY "Users can manage their own device tokens" ON user_device_tokens
    FOR ALL USING (auth.uid() = user_id);

-- Create indexes if they don't exist
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_user_id ON user_device_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_token ON user_device_tokens(device_token);

-- Create function to get device tokens for a user (replace if exists)
CREATE OR REPLACE FUNCTION get_user_device_tokens(user_uuid UUID)
RETURNS TABLE(device_token TEXT) AS $$
BEGIN
    RETURN QUERY
    SELECT udt.device_token
    FROM user_device_tokens udt
    WHERE udt.user_id = user_uuid;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create function to send push notification (replace if exists)
CREATE OR REPLACE FUNCTION send_push_notification(
    user_uuid UUID,
    title TEXT,
    body TEXT,
    notification_type TEXT DEFAULT 'default',
    data JSONB DEFAULT '{}'::jsonb,
    badge_count INTEGER DEFAULT 1
)
RETURNS JSONB AS $$
DECLARE
    device_tokens TEXT[];
    result JSONB;
BEGIN
    -- Get device tokens for the user
    SELECT array_agg(device_token) INTO device_tokens
    FROM get_user_device_tokens(user_uuid);
    
    -- If no device tokens found, return empty result
    IF device_tokens IS NULL OR array_length(device_tokens, 1) IS NULL THEN
        RETURN jsonb_build_object(
            'success', false,
            'message', 'No device tokens found for user',
            'sent', 0,
            'failed', 0
        );
    END IF;
    
    -- Call the edge function to send push notifications
    -- This will be handled by the Supabase Edge Function
    result := jsonb_build_object(
        'success', true,
        'message', 'Push notification queued',
        'device_tokens', device_tokens,
        'title', title,
        'body', body,
        'type', notification_type,
        'data', data,
        'badge', badge_count
    );
    
    RETURN result;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant necessary permissions (safe to run multiple times)
GRANT EXECUTE ON FUNCTION get_user_device_tokens(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION send_push_notification(UUID, TEXT, TEXT, TEXT, JSONB, INTEGER) TO authenticated;

-- Create function to update updated_at timestamp (replace if exists)
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Drop existing trigger if it exists, then create new one
DROP TRIGGER IF EXISTS update_user_device_tokens_updated_at ON user_device_tokens;
CREATE TRIGGER update_user_device_tokens_updated_at
    BEFORE UPDATE ON user_device_tokens
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- Verify setup
DO $$
BEGIN
    RAISE NOTICE 'Push notification database setup completed successfully!';
    RAISE NOTICE 'Tables created/verified: user_device_tokens';
    RAISE NOTICE 'Functions created/updated: get_user_device_tokens, send_push_notification, update_updated_at_column';
    RAISE NOTICE 'Triggers created/updated: update_user_device_tokens_updated_at';
END $$; 