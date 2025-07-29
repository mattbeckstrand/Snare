#!/bin/bash

echo "🔗 Deep Link Production Debug Script"
echo "===================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SUPABASE_URL="https://azxbkaquruqaqralmiaz.supabase.co"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"
USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo -e "${BLUE}📋 Phase 1: Deep Link URL Construction Test${NC}"
echo "=================================================="

echo -e "${YELLOW}🔍 Testing deep link URL construction in edge function...${NC}"

# Test 1: Send a notification with deep link data and capture the response
echo "📤 Sending test notification with deep link data..."

RESPONSE=$(curl -s -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🔗 Deep Link Test\",
    \"body\": \"Testing deep link navigation\",
    \"type\": \"like\",
    \"data\": {
      \"review_id\": \"test-review-123\",
      \"content_type\": \"review\",
      \"content_title\": \"Test Album\",
      \"liker_id\": \"test-user-456\",
      \"liker_name\": \"Test User\"
    }
  }")

echo "📡 Response: $RESPONSE"

echo ""
echo -e "${BLUE}📋 Phase 2: Manual Deep Link Testing${NC}"
echo "============================================="

echo -e "${YELLOW}📱 Manual Testing Steps:${NC}"
echo "1. Make sure your app is installed from a Release build (.ipa file)"
echo "2. Put the app in the background"
echo "3. Send the test notification above"
echo "4. Tap the notification"
echo "5. Check if the app opens and navigates to the correct screen"
echo ""

echo -e "${BLUE}📋 Phase 3: Debug Information Collection${NC}"
echo "==============================================="

echo -e "${YELLOW}🔍 Check these logs in Xcode console:${NC}"
echo ""
echo "Look for these log patterns:"
echo "• 🔔 [PushNotificationService] - Push notification handling"
echo "• 🔗 [DeepLinkService] - Deep link processing"
echo "• 🔗 [ContentView] - Navigation handling"
echo "• 🎯 [ContentView] - Tab switching"
echo ""

echo -e "${BLUE}📋 Phase 4: Common Deep Link Issues${NC}"
echo "==========================================="

echo -e "${YELLOW}🔍 Potential Issues to Check:${NC}"
echo ""
echo "1. **URL Scheme Registration**:"
echo "   - Check Info.plist has correct CFBundleURLTypes"
echo "   - Verify 'snare' scheme is registered"
echo ""
echo "2. **App State Management**:"
echo "   - Check if app is properly handling onOpenURL in RootView"
echo "   - Verify DeepLinkService is being called"
echo ""
echo "3. **Navigation State**:"
echo "   - Check if ContentView is properly handling shouldNavigate"
echo "   - Verify tab switching is working"
echo ""
echo "4. **Production vs Development**:"
echo "   - Check if there are any #if DEBUG conditionals affecting deep links"
echo "   - Verify Release build has all necessary code"
echo ""

echo -e "${BLUE}📋 Phase 5: Quick Fixes to Try${NC}"
echo "====================================="

echo -e "${YELLOW}🔧 Immediate Actions:${NC}"
echo ""
echo "1. **Redeploy Edge Function**:"
echo "   supabase functions deploy send-push-notification"
echo ""
echo "2. **Clear App State**:"
echo "   - Delete app from device"
echo "   - Reinstall from Release build"
echo "   - Grant notification permissions again"
echo ""
echo "3. **Test URL Scheme Manually**:"
echo "   - Open Safari on device"
echo "   - Type: snare://notification/test?type=like&review_id=test"
echo "   - Check if app opens"
echo ""

echo -e "${GREEN}✅ Debug script completed!${NC}"
echo ""
echo "🎯 Next Steps:"
echo "1. Run the manual tests above"
echo "2. Check Xcode console logs"
echo "3. Try the quick fixes if needed"
echo "4. Report back with specific error messages or behavior" 