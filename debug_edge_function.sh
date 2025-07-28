#!/bin/bash

# Debug Edge Function Script
# This script helps debug the edge function issues

echo "🔍 Debugging Edge Function Issues"
echo "================================="

# Supabase configuration from Info.plist
PROJECT_URL="azxbkaquruqaqralmiaz"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"

echo "✅ Using Supabase project: $PROJECT_URL"
echo "✅ Anon key: ${ANON_KEY:0:20}..."

# Test 1: Check if the edge function is accessible
echo ""
echo "🔍 Test 1: Checking edge function accessibility..."
RESPONSE=$(curl -s -w "\nHTTP_STATUS:%{http_code}" -X POST \
  "https://$PROJECT_URL.supabase.co/functions/v1/send-push-notification" \
  -H "Authorization: Bearer $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{"userId": "test-user-id", "title": "Test", "body": "Test"}')

HTTP_STATUS=$(echo "$RESPONSE" | grep "HTTP_STATUS:" | cut -d: -f2)
RESPONSE_BODY=$(echo "$RESPONSE" | grep -v "HTTP_STATUS:")

echo "📡 HTTP Status: $HTTP_STATUS"
echo "📡 Response Body: $RESPONSE_BODY"

# Test 2: Check edge function logs
echo ""
echo "🔍 Test 2: Checking edge function logs..."
echo "📋 Run this command to see edge function logs:"
echo "   supabase functions logs send-push-notification --follow"
echo ""

# Test 3: Check if we can access the database directly
echo "🔍 Test 3: Testing direct database access..."
echo "📋 Run this SQL query in Supabase SQL Editor to check table access:"
echo ""
echo "SELECT COUNT(*) as token_count FROM user_device_tokens;"
echo ""
echo "If this returns a number (even 0), the table is accessible."
echo "If it returns an error, there's a permission issue."
echo ""

# Test 4: Check RLS policies
echo "🔍 Test 4: Checking RLS policies..."
echo "📋 Run this SQL query to verify policies:"
echo ""
echo "SELECT policyname, cmd, qual, with_check FROM pg_policies WHERE tablename = 'user_device_tokens';"
echo ""

# Test 5: Test with a real user ID
echo "🔍 Test 5: Testing with a real user ID..."
echo "📋 To test with a real user, you need to:"
echo "   1. Open your app and log in"
echo "   2. Check the app logs for device token registration"
echo "   3. Use that user ID in the test"
echo ""

echo "🎯 Debug Summary:"
echo "================"
echo "1. Edge function is responding (HTTP $HTTP_STATUS)"
echo "2. Need to check edge function logs for detailed error"
echo "3. Need to verify database table access"
echo "4. Need to verify RLS policies are correct"
echo "5. Need to test with a real user ID that has device tokens"
echo ""
echo "✅ Debug script completed!" 