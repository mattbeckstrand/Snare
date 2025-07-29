#!/bin/bash

echo "🔍 Debugging Persistent BadDeviceToken Issue"
echo "============================================"
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}📋 Step 1: Check Database for Device Tokens${NC}"
echo "=============================================="

echo "Let's check if there are any device tokens in the database:"
echo ""

# Test user ID
USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "Testing with user ID: $USER_ID"
echo ""

# Make a test call to see what device tokens exist
TEST_RESPONSE=$(curl -s -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🔍 Debug Test\",
    \"body\": \"Checking device tokens in database\",
    \"type\": \"test\",
    \"data\": { \"type\": \"debug_test\" }
  }")

echo "Response: $TEST_RESPONSE"
echo ""

if [[ $TEST_RESPONSE == *"No device tokens found"* ]]; then
    echo -e "${GREEN}✅ Database is clean - no device tokens found${NC}"
    echo "This means the SQL DELETE worked correctly."
    echo ""
    echo -e "${YELLOW}⚠️  The issue might be:${NC}"
    echo "1. App not generating new device tokens"
    echo "2. App not sending tokens to backend"
    echo "3. App not installed on device"
    echo "4. App not granted notification permissions"
    echo ""
elif [[ $TEST_RESPONSE == *"BadDeviceToken"* ]]; then
    echo -e "${RED}❌ Still getting BadDeviceToken errors${NC}"
    echo "This means there are still old device tokens in the database."
    echo ""
    echo -e "${YELLOW}🔧 Let's force clear the database:${NC}"
    echo "Run this SQL in Supabase dashboard:"
    echo ""
    echo "DELETE FROM user_device_tokens WHERE user_id = '$USER_ID';"
    echo ""
    echo "Or to clear ALL tokens:"
    echo "DELETE FROM user_device_tokens;"
    echo ""
else
    echo -e "${YELLOW}⚠️  Unexpected response${NC}"
    echo "Response: $TEST_RESPONSE"
fi

echo ""
echo -e "${BLUE}📋 Step 2: Check App Configuration${NC}"
echo "====================================="

echo "Verify your app is configured correctly:"
echo ""
echo "1. Are you testing on a PHYSICAL device (not simulator)?"
echo "   • Simulators don't generate real device tokens"
echo ""
echo "2. Is the app installed and running?"
echo "   • The app must be running to generate device tokens"
echo ""
echo "3. Are notification permissions granted?"
echo "   • Check iOS Settings → Notifications → Snare"
echo ""
echo "4. Is the app signed with the correct team?"
echo "   • Check Xcode → Signing & Capabilities"
echo "   • Team should be: ACT2996D3M"
echo "   • Bundle ID should be: com.jackqcook.snare"
echo ""

echo -e "${BLUE}📋 Step 3: Check Xcode Console${NC}"
echo "====================================="

echo "When you run the app, check Xcode console for these messages:"
echo ""
echo "✅ Good signs:"
echo "   • '✅ [AppDelegate] Device Token received: [token]'"
echo "   • '✅ Device token successfully sent to backend: [token]'"
echo ""
echo "❌ Bad signs:"
echo "   • '❌ Failed to register for remote notifications'"
echo "   • '❌ Failed to send device token to backend'"
echo "   • No device token messages at all"
echo ""

echo -e "${BLUE}📋 Step 4: Force Regenerate Device Tokens${NC}"
echo "============================================="

echo "Complete these steps in order:"
echo ""
echo "1. Delete the Snare app from your iPhone completely"
echo "2. In Xcode, clean the build folder:"
echo "   • Product → Clean Build Folder"
echo "3. Build and run the app again"
echo "4. When prompted, grant notification permissions"
echo "5. Log in to the app"
echo "6. Check Xcode console for device token messages"
echo ""

echo -e "${BLUE}📋 Step 5: Test After Regeneration${NC}"
echo "========================================="

echo "After completing Step 4, test with:"
echo ""
echo "./test_production_notifications.sh"
echo ""

echo -e "${YELLOW}🎯 Most Likely Issues:${NC}"
echo "========================"
echo ""
echo "1. App not generating new tokens after reinstall"
echo "2. App not sending tokens to backend"
echo "3. Database still has old tokens (try the SQL again)"
echo "4. Testing on simulator instead of device"
echo "5. Notification permissions not granted"
echo ""

echo "Let me know what you see in the Xcode console when you reinstall the app!" 