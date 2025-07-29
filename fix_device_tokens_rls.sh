#!/bin/bash

echo "🔧 Fixing RLS Policies for Device Tokens"
echo "======================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}📋 Step 1: Check Current RLS Policies${NC}"
echo "=========================================="

echo "Run this SQL in your Supabase dashboard to see current policies:"
echo ""
echo "SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check"
echo "FROM pg_policies WHERE tablename = 'user_device_tokens';"
echo ""

echo -e "${BLUE}📋 Step 2: Fix RLS Policies${NC}"
echo "================================"

echo "Run this SQL to fix the RLS policies:"
echo ""

cat << 'EOF'
-- Drop existing policies to start fresh
DROP POLICY IF EXISTS "Users can view own device tokens" ON user_device_tokens;
DROP POLICY IF EXISTS "Users can insert own device tokens" ON user_device_tokens;
DROP POLICY IF EXISTS "Users can update own device tokens" ON user_device_tokens;
DROP POLICY IF EXISTS "Users can delete own device tokens" ON user_device_tokens;
DROP POLICY IF EXISTS "Service role can access all device tokens" ON user_device_tokens;

-- Create proper RLS policies
-- Users can view their own device tokens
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
EOF

echo ""
echo -e "${BLUE}📋 Step 3: Verify RLS is Enabled${NC}"
echo "====================================="

echo "Make sure RLS is enabled on the table:"
echo ""
echo "ALTER TABLE user_device_tokens ENABLE ROW LEVEL SECURITY;"
echo ""

echo -e "${BLUE}📋 Step 4: Test the Fix${NC}"
echo "============================="

echo "After running the SQL above:"
echo ""
echo "1. Restart your app on your device"
echo "2. Check Xcode console for device token registration"
echo "3. Look for: '✅ [PushNotificationService] Device token successfully sent to backend'"
echo "4. Run this SQL to verify tokens are stored:"
echo "   SELECT COUNT(*) as total_tokens FROM user_device_tokens;"
echo ""

echo -e "${BLUE}📋 Step 5: Test Notifications${NC}"
echo "================================="

echo "Once tokens are being stored, test notifications:"
echo ""
echo "./test_production_notifications.sh"
echo ""

echo -e "${YELLOW}🎯 Common RLS Issues:${NC}"
echo "============================"
echo "1. Missing INSERT policy for authenticated users"
echo "2. Service role policy not allowing edge function access"
echo "3. RLS enabled but no policies created"
echo "4. Policies with incorrect conditions"
echo ""

echo -e "${GREEN}✅ Expected Results:${NC}"
echo "========================"
echo "After fixing RLS policies:"
echo "• Device tokens should be stored in database"
echo "• Edge function should find device tokens"
echo "• Push notifications should work"
echo "• No more 'No device tokens found' errors"
echo ""

echo -e "${BLUE}🔍 If Still Not Working:${NC}"
echo "==============================="
echo "1. Check if user is authenticated when token is sent"
echo "2. Verify the user_id matches between app and database"
echo "3. Check for any error messages in app logs"
echo "4. Try temporarily disabling RLS for testing:"
echo "   ALTER TABLE user_device_tokens DISABLE ROW LEVEL SECURITY;"
echo "" 