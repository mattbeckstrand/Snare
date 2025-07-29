#!/bin/bash

echo "🔍 Debugging Device Token Storage Issue"
echo "======================================"
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}📋 Step 1: Check Database for Device Tokens${NC}"
echo "=============================================="

echo "Run this SQL in your Supabase dashboard:"
echo ""
echo "SELECT COUNT(*) as total_tokens FROM user_device_tokens;"
echo ""

echo -e "${BLUE}📋 Step 2: Check RLS Policies${NC}"
echo "====================================="

echo "Run this SQL to check if RLS policies are blocking access:"
echo ""
echo "SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check"
echo "FROM pg_policies WHERE tablename = 'user_device_tokens';"
echo ""

echo -e "${BLUE}📋 Step 3: Check User Authentication${NC}"
echo "============================================="

echo "The app logs show device tokens are being generated and sent, but they're not appearing in the database."
echo "This suggests one of these issues:"
echo ""
echo "1. ${YELLOW}User not authenticated when token is sent${NC}"
echo "   - Check if user is logged in when device token is received"
echo "   - Look for authentication errors in app logs"
echo ""
echo "2. ${YELLOW}RLS policies blocking the insert${NC}"
echo "   - The user_device_tokens table has RLS enabled"
echo "   - Users can only insert their own tokens"
echo "   - Service role can access all tokens"
echo ""
echo "3. ${YELLOW}Database connection issues${NC}"
echo "   - Network connectivity problems"
echo "   - Supabase service issues"
echo ""

echo -e "${BLUE}📋 Step 4: Manual Database Test${NC}"
echo "====================================="

echo "To test if the database is accessible, run this SQL:"
echo ""
echo "INSERT INTO user_device_tokens (user_id, device_token, is_active) VALUES ('8e3c4a5a-51ad-4292-bdaa-4ef6820e6948', 'test_token_123', true);"
echo ""

echo -e "${BLUE}📋 Step 5: Check App Authentication Status${NC}"
echo "================================================"

echo "In your app logs, look for:"
echo ""
echo "✅ Authentication successful:"
echo "   - User session established"
echo "   - No authentication errors"
echo ""
echo "❌ Authentication issues:"
echo "   - 'Failed to get user session'"
echo "   - 'User not authenticated'"
echo "   - Any auth-related errors"
echo ""

echo -e "${BLUE}📋 Step 6: Force Token Registration${NC}"
echo "=========================================="

echo "If the user is authenticated, try forcing token registration:"
echo ""
echo "1. In your app, go to Settings → Notifications"
echo "2. Toggle notifications off and on"
echo "3. Check Xcode console for new device token messages"
echo "4. Look for any error messages in the registration process"
echo ""

echo -e "${BLUE}📋 Step 7: Test with Service Role${NC}"
echo "====================================="

echo "To bypass RLS policies for testing, you can temporarily use the service role:"
echo ""
echo "1. Go to Supabase Dashboard → Settings → API"
echo "2. Copy the 'service_role' key (not anon key)"
echo "3. Test the edge function with service role authentication"
echo ""

echo -e "${YELLOW}🎯 Most Likely Issue:${NC}"
echo "=============================="
echo "The user is not properly authenticated when the device token is being registered."
echo "The app shows 'Device token successfully sent to backend' but this might be misleading."
echo ""
echo "Check if the user is logged in when the device token is received and sent."
echo ""

echo -e "${GREEN}✅ Next Steps:${NC}"
echo "=================="
echo "1. Run the SQL queries above to check database status"
echo "2. Check if user is authenticated when token is sent"
echo "3. Look for any error messages in the app logs"
echo "4. Try forcing a new device token registration"
echo "" 