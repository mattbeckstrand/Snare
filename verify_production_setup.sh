#!/bin/bash

echo "🔍 Production APNs Setup Verification"
echo "===================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

SUPABASE_URL="https://azxbkaquruqaqralmiaz.supabase.co"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"
USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo -e "${BLUE}📋 Step 1: Check Current Device Tokens${NC}"
echo "Checking if you have registered device tokens..."
echo ""

TOKEN_COUNT=$(curl -s -X GET "$SUPABASE_URL/rest/v1/user_device_tokens?select=count" \
  -H "apikey: $ANON_KEY" \
  -H "Authorization: Bearer $ANON_KEY" | grep -o '[0-9]*')

if [[ $TOKEN_COUNT -gt 0 ]]; then
    echo -e "${GREEN}✅ Found $TOKEN_COUNT device token(s)${NC}"
    echo ""
    
    echo -e "${BLUE}📋 Step 2: Test Production Notification${NC}"
    echo "Sending a test notification to verify production APNs..."
    echo ""
    
    RESPONSE=$(curl -s -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
      -H "Content-Type: application/json" \
      -H "Authorization: Bearer $ANON_KEY" \
      -d "{
        \"userId\": \"$USER_ID\",
        \"title\": \"🎉 Production Verified!\",
        \"body\": \"Your production APNs setup is working correctly!\",
        \"type\": \"test\",
        \"data\": { \"type\": \"test\" }
      }")
    
    echo "Response: $RESPONSE"
    echo ""
    
    if [[ $RESPONSE == *"successful"* ]] || [[ $RESPONSE == *"success"* ]]; then
        echo -e "${GREEN}🎉 SUCCESS! Production APNs is working!${NC}"
        echo ""
        echo "✅ Your setup is ready for App Store distribution!"
        echo "✅ Notifications should appear on your device"
        echo "✅ No more BadDeviceToken errors"
    else
        echo -e "${RED}❌ FAILED! Check the response above for errors.${NC}"
        echo ""
        echo "🔍 Common issues:"
        echo "  - App not in background"
        echo "  - Notification permissions not granted"
        echo "  - Device token not properly registered"
        echo "  - APNs configuration mismatch"
    fi
else
    echo -e "${YELLOW}⚠️ No device tokens found${NC}"
    echo ""
    echo "This means either:"
    echo "1. You haven't installed the production build yet"
    echo "2. The app hasn't registered for notifications"
    echo "3. The device token wasn't saved to the database"
    echo ""
    echo "📱 Next steps:"
    echo "1. Make sure you installed the .ipa file (not running from Xcode)"
    echo "2. Open the app and grant notification permissions"
    echo "3. Log in to the app"
    echo "4. Check Xcode console for device token registration"
    echo "5. Run this script again"
fi

echo ""
echo -e "${BLUE}📋 Step 3: Environment Verification${NC}"
echo "Current APNs environment:"
APNS_ENV=$(supabase secrets list | grep APNS_ENVIRONMENT)
echo "$APNS_ENV"
echo ""

if [[ $APNS_ENV == *"production"* ]]; then
    echo -e "${GREEN}✅ APNs environment is set to production${NC}"
else
    echo -e "${RED}❌ APNs environment is NOT set to production${NC}"
fi

echo ""
echo "🔧 If you need to switch environments:"
echo "  Sandbox (for development): supabase secrets set APNS_ENVIRONMENT=sandbox"
echo "  Production (for App Store): supabase secrets set APNS_ENVIRONMENT=production"
echo "" 