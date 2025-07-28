-- Add missing RLS policies for user_device_tokens table

-- Add SELECT policy for users to view their own device tokens
CREATE POLICY "Users can view own device tokens" ON user_device_tokens
    FOR SELECT USING (auth.uid() = user_id);

-- Add service role policy to allow edge function to access all device tokens
CREATE POLICY "Service role can access all device tokens" ON user_device_tokens
    FOR ALL USING (auth.role() = 'service_role');

-- Verify the policies are created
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
WHERE tablename = 'user_device_tokens'
ORDER BY cmd, policyname; 