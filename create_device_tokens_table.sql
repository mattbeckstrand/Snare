-- Check if user_device_tokens table exists
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM information_schema.tables WHERE table_name = 'user_device_tokens') THEN
        -- Create the user_device_tokens table
        CREATE TABLE user_device_tokens (
            id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
            user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
            device_token TEXT NOT NULL,
            is_active BOOLEAN DEFAULT true,
            created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
            updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
            UNIQUE(user_id, device_token)
        );
        
        -- Create index for faster lookups
        CREATE INDEX idx_user_device_tokens_user_id ON user_device_tokens(user_id);
        CREATE INDEX idx_user_device_tokens_active ON user_device_tokens(is_active);
        
        -- Enable RLS (Row Level Security)
        ALTER TABLE user_device_tokens ENABLE ROW LEVEL SECURITY;
        
        -- Create RLS policies
        -- Users can only see their own device tokens
        CREATE POLICY "Users can view own device tokens" ON user_device_tokens
            FOR SELECT USING (auth.uid() = user_id);
        
        -- Users can insert their own device tokens
        CREATE POLICY "Users can insert own device tokens" ON user_device_tokens
            FOR INSERT WITH CHECK (auth.uid() = user_id);
        
        -- Users can update their own device tokens
        CREATE POLICY "Users can update own device tokens" ON user_device_tokens
            FOR UPDATE USING (auth.uid() = user_id);
        
        -- Users can delete their own device tokens
        CREATE POLICY "Users can delete own device tokens" ON user_device_tokens
            FOR DELETE USING (auth.uid() = user_id);
        
        -- Service role can access all device tokens (for edge function)
        CREATE POLICY "Service role can access all device tokens" ON user_device_tokens
            FOR ALL USING (auth.role() = 'service_role');
        
        RAISE NOTICE 'user_device_tokens table created successfully';
    ELSE
        RAISE NOTICE 'user_device_tokens table already exists';
    END IF;
END $$;

-- Check current table structure
SELECT 
    column_name, 
    data_type, 
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_name = 'user_device_tokens'
ORDER BY ordinal_position;

-- Check RLS policies
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual,
    with_check
FROM pg_policies 
WHERE tablename = 'user_device_tokens'; 