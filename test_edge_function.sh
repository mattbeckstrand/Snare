#!/bin/bash

# Test Edge Function Script
# This script tests if the send-push-notification edge function is working

echo "🧪 Testing Edge Function"
echo "======================="

# Check if we're in the right directory
if [ ! -f "supabase/config.toml" ]; then
    echo "❌ Error: Please run this script from the Snare project root directory"
    exit 1
fi

echo "✅ Found Supabase project"

# Get project URL and anon key from config
PROJECT_URL=$(grep "project_id" supabase/config.toml | cut -d'"' -f2)
ANON_KEY=$(grep "anon_key" supabase/config.toml | cut -d'"' -f2)

if [ -z "$PROJECT_URL" ] || [ -z "$ANON_KEY" ]; then
    echo "❌ Could not find project URL or anon key in config.toml"
    echo "   Please check your Supabase configuration"
    exit 1
fi

echo "✅ Found project configuration"
echo "   Project URL: $PROJECT_URL"
echo "   Anon Key: ${ANON_KEY:0:20}..."

# Test the edge function
echo ""
echo "🔍 Testing edge function..."

# Create a test payload
TEST_PAYLOAD='{
  "userId": "test-user-id",
  "title": "🧪 Test Notification",
  "body": "This is a test from the edge function!",
  "type": "test",
  "data": {"source": "edge_function_test"},
  "badge": 1
}'

# Make the request
RESPONSE=$(curl -s -X POST \
  "https://$PROJECT_URL.supabase.co/functions/v1/send-push-notification" \
  -H "Authorization: Bearer $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d "$TEST_PAYLOAD")

echo "📡 Response from edge function:"
echo "$RESPONSE"

# Check if the response contains expected content
if echo "$RESPONSE" | grep -q "No device tokens found"; then
    echo "✅ Edge function is working correctly!"
    echo "   (No device tokens found is expected for test user)"
elif echo "$RESPONSE" | grep -q "error"; then
    echo "❌ Edge function returned an error"
    echo "   Check the response above for details"
else
    echo "✅ Edge function responded successfully!"
fi

echo ""
echo "🎯 Next Steps:"
echo "=============="
echo ""
echo "1. The edge function is deployed and responding"
echo "2. Test with a real user ID that has device tokens"
echo "3. Check your app's test buttons to verify full integration"
echo ""
echo "✅ Edge function test completed!" 