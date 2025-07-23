-- Comprehensive Push Notification Database Setup
-- Run this script in your Supabase SQL editor to ensure all components are properly set up

-- Step 1: Create user_device_tokens table if it doesn't exist
CREATE TABLE IF NOT EXISTS user_device_tokens (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    device_token TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'ios',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, device_token)
);

-- Step 2: Enable RLS on user_device_tokens
ALTER TABLE user_device_tokens ENABLE ROW LEVEL SECURITY;

-- Step 3: Drop existing policies if they exist, then create new ones
DROP POLICY IF EXISTS "Users can manage their own device tokens" ON user_device_tokens;
CREATE POLICY "Users can manage their own device tokens" ON user_device_tokens
    FOR ALL USING (auth.uid() = user_id);

-- Step 4: Create indexes if they don't exist
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_user_id ON user_device_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_user_device_tokens_token ON user_device_tokens(device_token);

-- Step 5: Create function to get device tokens for a user (replace if exists)
CREATE OR REPLACE FUNCTION get_user_device_tokens(user_uuid UUID)
RETURNS TABLE(device_token TEXT) AS $$
BEGIN
    RETURN QUERY
    SELECT udt.device_token
    FROM user_device_tokens udt
    WHERE udt.user_id = user_uuid;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Step 6: Create function to send push notification (replace if exists)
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

-- Step 7: Grant necessary permissions
GRANT EXECUTE ON FUNCTION get_user_device_tokens(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION send_push_notification(UUID, TEXT, TEXT, TEXT, JSONB, INTEGER) TO authenticated;

-- Step 8: Create trigger to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_user_device_tokens_updated_at
    BEFORE UPDATE ON user_device_tokens
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- Step 9: Verify the setup
DO $$
BEGIN
    -- Check if table exists
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'user_device_tokens') THEN
        RAISE NOTICE '✅ user_device_tokens table exists';
    ELSE
        RAISE NOTICE '❌ user_device_tokens table does not exist';
    END IF;
    
    -- Check if functions exist
    IF EXISTS (SELECT FROM information_schema.routines WHERE routine_name = 'get_user_device_tokens') THEN
        RAISE NOTICE '✅ get_user_device_tokens function exists';
    ELSE
        RAISE NOTICE '❌ get_user_device_tokens function does not exist';
    END IF;
    
    IF EXISTS (SELECT FROM information_schema.routines WHERE routine_name = 'send_push_notification') THEN
        RAISE NOTICE '✅ send_push_notification function exists';
    ELSE
        RAISE NOTICE '❌ send_push_notification function does not exist';
    END IF;
    
    -- Check device token count
    RAISE NOTICE '📱 Total device tokens in database: %', (SELECT COUNT(*) FROM user_device_tokens);
END $$; 