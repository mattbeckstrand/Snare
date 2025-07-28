#!/bin/bash

# Simple Notification Test Script (SANDBOX MODE)
# This tests the sandbox edge function directly

echo "🧪 Simple Notification Test (SANDBOX MODE)"
echo "=========================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

# Your sandbox Supabase URL and anon key
SUPABASE_URL="https://azxbkaquruqaqralmiaz.supabase.co"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"

# Test user ID (you'll need to replace this with a real user ID from your app)
USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo -e "${BLUE}Testing with:${NC}"
echo "  Supabase URL: $SUPABASE_URL"
echo "  User ID: $USER_ID"
echo "  Environment: SANDBOX (Development)"
echo ""

# Test 1: Simple like notification
echo -e "${BLUE}Test 1: Like Notification${NC}"
curl -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"John liked your review\",
    \"body\": \"They liked your review of Midnights\",
    \"type\": \"like\",
    \"data\": {
      \"review_id\": \"550e8400-e29b-41d4-a716-446655440000\",
      \"content_type\": \"review\",
      \"content_title\": \"Midnights\",
      \"liker_id\": \"550e8400-e29b-41d4-a716-446655440001\",
      \"liker_name\": \"John Doe\"
    }
  }"
echo ""
echo ""

# Test 2: Follow notification
echo -e "${BLUE}Test 2: Follow Notification${NC}"
curl -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"Alex started following you\",
    \"body\": \"They're now following your music journey\",
    \"type\": \"follow\",
    \"data\": {
      \"follower_id\": \"550e8400-e29b-41d4-a716-446655440008\",
      \"follower_name\": \"Alex Brown\"
    }
  }"
echo ""
echo ""

# Test 3: Comment notification
echo -e "${BLUE}Test 3: Comment Notification${NC}"
curl -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"Mike commented on your review\",
    \"body\": \"They commented: 'Great review!'\",
    \"type\": \"comment\",
    \"data\": {
      \"review_id\": \"550e8400-e29b-41d4-a716-446655440000\",
      \"comment_id\": \"550e8400-e29b-41d4-a716-446655440004\",
      \"content_type\": \"review\",
      \"comment_content\": \"Great review!\",
      \"commenter_id\": \"550e8400-e29b-41d4-a716-446655440005\",
      \"commenter_name\": \"Mike Johnson\"
    }
  }"
echo ""
echo ""

echo -e "${GREEN}✅ Tests completed!${NC}"
echo ""
echo "📱 To receive notifications:"
echo "1. Open the Snare app on your device"
echo "2. Sign in with your account"
echo "3. Allow push notifications when prompted"
echo "4. Wait for the app to register your device token"
echo "5. Run this test script again"
echo ""
echo "🔗 Once notifications are working:"
echo "1. Tap each notification to test deep linking"
echo "2. Verify they navigate to the correct screens"
echo "3. Check the console logs for debugging info" 