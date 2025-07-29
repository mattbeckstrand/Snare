#!/bin/bash

echo "🧪 Comprehensive Production APNs Test"
echo "====================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Supabase configuration
SUPABASE_URL="https://azxbkaquruqaqralmiaz.supabase.co"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"

echo -e "${BLUE}📋 Test 1: Verify Supabase Configuration${NC}"
echo "=============================================="

# Check if all required secrets are set
echo "Checking APNs secrets in Supabase..."
APNS_SECRETS=$(supabase secrets list | grep APNS)

REQUIRED_SECRETS=("APNS_ENVIRONMENT" "APNS_KEY_ID" "APNS_TEAM_ID" "APNS_BUNDLE_ID" "APNS_PRIVATE_KEY")
ALL_SECRETS_PRESENT=true

for secret in "${REQUIRED_SECRETS[@]}"; do
    if echo "$APNS_SECRETS" | grep -q "$secret"; then
        echo -e "${GREEN}✅ $secret is set${NC}"
    else
        echo -e "${RED}❌ $secret is missing${NC}"
        ALL_SECRETS_PRESENT=false
    fi
done

if [ "$ALL_SECRETS_PRESENT" = false ]; then
    echo -e "${RED}❌ Missing required APNs secrets. Cannot proceed with test.${NC}"
    exit 1
fi

echo ""
echo -e "${BLUE}📋 Test 2: Verify Edge Function Deployment${NC}"
echo "============================================="

# Test edge function connectivity
echo "Testing edge function connectivity..."
RESPONSE=$(curl -s -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d '{"userId": "test", "title": "Test", "body": "Test"}')

if [[ $RESPONSE == *"error"* ]]; then
    echo -e "${YELLOW}⚠️  Edge function is responding (expected error for test user)${NC}"
    echo "   Response: $RESPONSE"
else
    echo -e "${GREEN}✅ Edge function is responding${NC}"
fi

echo ""
echo -e "${BLUE}📋 Test 3: Test APNs JWT Generation${NC}"
echo "====================================="

# Test JWT generation by calling the edge function with a real user ID
# First, let's check if there are any device tokens in the database
echo "Checking for existing device tokens..."

# Create a test notification to a real user (if available)
USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "Testing APNs JWT generation with user: $USER_ID"
JWT_TEST_RESPONSE=$(curl -s -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🧪 Production APNs Test\",
    \"body\": \"Testing JWT generation and APNs configuration\",
    \"type\": \"test\",
    \"data\": { \"type\": \"production_test\" }
  }")

echo "JWT Test Response: $JWT_TEST_RESPONSE"

if [[ $JWT_TEST_RESPONSE == *"success"* ]] || [[ $JWT_TEST_RESPONSE == *"successful"* ]]; then
    echo -e "${GREEN}✅ JWT generation successful! APNs configuration is working.${NC}"
elif [[ $JWT_TEST_RESPONSE == *"No device tokens found"* ]]; then
    echo -e "${YELLOW}⚠️  No device tokens found for user (expected if app not installed)${NC}"
    echo "   This is normal if you haven't installed the app yet."
elif [[ $JWT_TEST_RESPONSE == *"BadDeviceToken"* ]]; then
    echo -e "${YELLOW}⚠️  Bad device token detected (expected if using old tokens)${NC}"
    echo "   This is normal - you need to regenerate device tokens."
elif [[ $JWT_TEST_RESPONSE == *"JWT"* ]] || [[ $JWT_TEST_RESPONSE == *"authentication"* ]]; then
    echo -e "${RED}❌ JWT generation failed${NC}"
    echo "   This indicates an issue with the APNs key configuration."
else
    echo -e "${YELLOW}⚠️  Unexpected response: $JWT_TEST_RESPONSE${NC}"
fi

echo ""
echo -e "${BLUE}📋 Test 4: Verify Production Configuration${NC}"
echo "============================================="

# Check configuration values
echo "Verifying production configuration values..."

# Check APNs environment
APNS_ENV_CHECK=$(supabase secrets list | grep APNS_ENVIRONMENT)
if [[ $APNS_ENV_CHECK == *"production"* ]]; then
    echo -e "${GREEN}✅ APNs Environment: Production${NC}"
else
    echo -e "${RED}❌ APNs Environment: Not production${NC}"
fi

# Check Key ID
KEY_ID_CHECK=$(supabase secrets list | grep APNS_KEY_ID)
if [[ $KEY_ID_CHECK == *"XPG65TL839"* ]]; then
    echo -e "${GREEN}✅ APNs Key ID: XPG65TL839${NC}"
else
    echo -e "${RED}❌ APNs Key ID: Not XPG65TL839${NC}"
fi

# Check Team ID
TEAM_ID_CHECK=$(supabase secrets list | grep APNS_TEAM_ID)
if [[ $TEAM_ID_CHECK == *"ACT2996D3M"* ]]; then
    echo -e "${GREEN}✅ Team ID: ACT2996D3M${NC}"
else
    echo -e "${RED}❌ Team ID: Not ACT2996D3M${NC}"
fi

# Check Bundle ID
BUNDLE_ID_CHECK=$(supabase secrets list | grep APNS_BUNDLE_ID)
if [[ $BUNDLE_ID_CHECK == *"com.jackqcook.snare"* ]]; then
    echo -e "${GREEN}✅ Bundle ID: com.jackqcook.snare${NC}"
else
    echo -e "${RED}❌ Bundle ID: Not com.jackqcook.snare${NC}"
fi

echo ""
echo -e "${BLUE}📋 Test 5: Production Readiness Assessment${NC}"
echo "============================================="

# Assess overall readiness
echo "Production APNs Readiness Assessment:"
echo ""

if [ "$ALL_SECRETS_PRESENT" = true ]; then
    echo -e "${GREEN}✅ All required APNs secrets are configured${NC}"
else
    echo -e "${RED}❌ Missing required APNs secrets${NC}"
fi

if [[ $JWT_TEST_RESPONSE != *"JWT"* ]] && [[ $JWT_TEST_RESPONSE != *"authentication"* ]]; then
    echo -e "${GREEN}✅ APNs JWT generation appears to be working${NC}"
else
    echo -e "${RED}❌ APNs JWT generation may have issues${NC}"
fi

if [[ $APNS_ENV_CHECK == *"production"* ]]; then
    echo -e "${GREEN}✅ APNs environment is set to production${NC}"
else
    echo -e "${RED}❌ APNs environment is not set to production${NC}"
fi

echo ""
echo -e "${BLUE}📋 Test 6: Next Steps for Full Testing${NC}"
echo "============================================="

echo "To complete production testing, you need to:"
echo ""
echo "1. Clear old device tokens from database:"
echo "   DELETE FROM user_device_tokens;"
echo ""
echo "2. Install the app on a physical device:"
echo "   • Build and run from Xcode"
echo "   • Grant notification permissions"
echo "   • Log in to the app"
echo ""
echo "3. Test actual notifications:"
echo "   ./test_production_notifications.sh"
echo ""
echo "4. Check edge function logs in Supabase dashboard:"
echo "   • Look for successful APNs responses"
echo "   • Verify no JWT or authentication errors"
echo ""

echo -e "${GREEN}🎉 Comprehensive Production APNs Test Complete!${NC}"
echo ""
echo "Based on this test, your production APNs configuration appears to be:"
if [ "$ALL_SECRETS_PRESENT" = true ] && [[ $JWT_TEST_RESPONSE != *"JWT"* ]] && [[ $APNS_ENV_CHECK == *"production"* ]]; then
    echo -e "${GREEN}✅ READY FOR PRODUCTION TESTING${NC}"
else
    echo -e "${YELLOW}⚠️  NEEDS ADDITIONAL CONFIGURATION${NC}"
fi 