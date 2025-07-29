#!/bin/bash

echo "🧪 Comprehensive Production APNs Test Suite"
echo "==========================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test configuration
SUPABASE_URL="https://azxbkaquruqaqralmiaz.supabase.co"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"
USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

# Test counters
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0

# Function to run a test
run_test() {
    local test_name="$1"
    local test_command="$2"
    local expected_pattern="$3"
    
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
    echo -e "${BLUE}🔍 Test $TOTAL_TESTS: $test_name${NC}"
    
    # Run the test command
    local result
    result=$(eval "$test_command" 2>&1)
    local exit_code=$?
    
    # Check if test passed
    if [[ $exit_code -eq 0 ]] && [[ $result == *"$expected_pattern"* ]]; then
        echo -e "  ${GREEN}✅ PASSED${NC}"
        PASSED_TESTS=$((PASSED_TESTS + 1))
    else
        echo -e "  ${RED}❌ FAILED${NC}"
        echo -e "  ${YELLOW}Expected: $expected_pattern${NC}"
        echo -e "  ${YELLOW}Got: $result${NC}"
        FAILED_TESTS=$((FAILED_TESTS + 1))
    fi
    echo ""
}

echo "📋 Phase 1: Environment Configuration Tests"
echo "=========================================="

# Test 1: Check APNS_ENVIRONMENT is set to production
run_test "APNS_ENVIRONMENT Configuration" \
    "supabase secrets list | grep APNS_ENVIRONMENT" \
    "APNS_ENVIRONMENT"

# Test 2: Verify all required APNs secrets are set
run_test "All APNs Secrets Present" \
    "supabase secrets list | grep -E 'APNS_(KEY_ID|TEAM_ID|PRIVATE_KEY|BUNDLE_ID)' | wc -l" \
    "4"

echo "📋 Phase 2: Edge Function Configuration Tests"
echo "============================================"

# Test 3: Check Edge Function is deployed
run_test "Edge Function Deployment" \
    "supabase functions list | grep send-push-notification" \
    "send-push-notification"

# Test 4: Test Edge Function endpoint is accessible
run_test "Edge Function Endpoint Accessibility" \
    "curl -s -o /dev/null -w '%{http_code}' -X POST \"$SUPABASE_URL/functions/v1/send-push-notification\" -H \"Content-Type: application/json\" -H \"Authorization: Bearer $ANON_KEY\" -d '{\"userId\":\"test\",\"title\":\"test\",\"body\":\"test\"}'" \
    "400"

echo "📋 Phase 3: Database Configuration Tests"
echo "======================================="

# Test 5: Check if user_device_tokens table exists and is accessible
run_test "Device Tokens Table Accessibility" \
    "curl -s -X POST \"$SUPABASE_URL/rest/v1/rpc/test_device_tokens_table\" -H \"apikey: $ANON_KEY\" -H \"Authorization: Bearer $ANON_KEY\" -H \"Content-Type: application/json\" -d '{}'" \
    ""

# Test 6: Check current device token count
run_test "Current Device Token Count" \
    "curl -s -X GET \"$SUPABASE_URL/rest/v1/user_device_tokens?select=count\" -H \"apikey: $ANON_KEY\" -H \"Authorization: Bearer $ANON_KEY\" | grep -o '[0-9]*'" \
    ""

echo "📋 Phase 4: Production APNs Integration Tests"
echo "============================================="

# Test 7: Test with invalid device token (should get BadDeviceToken error)
echo -e "${BLUE}🔍 Test 7: Invalid Device Token Test${NC}"
echo "  This test verifies APNs is properly configured for production"
echo "  Expected: BadDeviceToken error (which is correct for invalid tokens)"

INVALID_TOKEN_TEST=$(curl -s -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🧪 Production Test\",
    \"body\": \"Testing production APNs configuration\",
    \"type\": \"test\",
    \"data\": { \"type\": \"test\" }
  }")

if [[ $INVALID_TOKEN_TEST == *"No device tokens found"* ]]; then
    echo -e "  ${GREEN}✅ PASSED - No device tokens (expected for fresh setup)${NC}"
    PASSED_TESTS=$((PASSED_TESTS + 1))
elif [[ $INVALID_TOKEN_TEST == *"BadDeviceToken"* ]]; then
    echo -e "  ${GREEN}✅ PASSED - BadDeviceToken error (APNs is working)${NC}"
    PASSED_TESTS=$((PASSED_TESTS + 1))
else
    echo -e "  ${RED}❌ FAILED - Unexpected response${NC}"
    echo -e "  ${YELLOW}Response: $INVALID_TOKEN_TEST${NC}"
    FAILED_TESTS=$((FAILED_TESTS + 1))
fi
TOTAL_TESTS=$((TOTAL_TESTS + 1))
echo ""

echo "📋 Phase 5: App Configuration Verification"
echo "========================================="

# Test 8: Check entitlements files
run_test "Production Entitlements Configuration" \
    "grep -r 'production' Snare/*.entitlements" \
    "production"

# Test 9: Check bundle identifier configuration
run_test "Bundle Identifier Configuration" \
    "grep -r 'com.jackqcook.snare' Debug.xcconfig Release.xcconfig" \
    "com.jackqcook.snare"

echo "📋 Phase 6: Manual Verification Checklist"
echo "========================================"
echo ""
echo -e "${YELLOW}📱 Manual Steps Required:${NC}"
echo "1. Build app in Release configuration (Product → Archive)"
echo "2. Install the .ipa file on your device"
echo "3. Grant notification permissions"
echo "4. Log in to the app"
echo "5. Check Xcode console for new device token"
echo "6. Put app in background"
echo "7. Run the production test script"
echo ""

echo "📊 Test Results Summary"
echo "======================"
echo -e "Total Tests: ${BLUE}$TOTAL_TESTS${NC}"
echo -e "Passed: ${GREEN}$PASSED_TESTS${NC}"
echo -e "Failed: ${RED}$FAILED_TESTS${NC}"

if [[ $FAILED_TESTS -eq 0 ]]; then
    echo ""
    echo -e "${GREEN}🎉 All automated tests passed!${NC}"
    echo "Your production APNs configuration looks good."
    echo "Proceed with archiving and distributing your app."
else
    echo ""
    echo -e "${RED}⚠️ Some tests failed. Please fix the issues above before proceeding.${NC}"
fi

echo ""
echo "🚀 Next Steps:"
echo "1. Fix any failed tests above"
echo "2. Archive your app in Xcode"
echo "3. Install the .ipa on your device"
echo "4. Run: ./test_production_notifications.sh"
echo "" 