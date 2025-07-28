#!/bin/bash

# Sandbox Notification Test Script
# Quick test for sandbox APNs environment

echo "🧪 Sandbox Notification Test"
echo "============================"
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

# Supabase URL and anon key
SUPABASE_URL="https://azxbkaquruqaqralmiaz.supabase.co"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"

# Test user ID
USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo -e "${BLUE}Testing Sandbox APNs:${NC}"
echo "  User ID: $USER_ID"
echo "  Environment: SANDBOX"
echo ""

# Simple test notification
echo -e "${BLUE}🎉 Sending Sandbox Test Notification${NC}"
response=$(curl -s -X POST "$SUPABASE_URL/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ANON_KEY" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🎉 Sandbox Test!\",
    \"body\": \"Notifications are now working with sandbox APNs!\",
    \"type\": \"test\",
    \"data\": { \"type\": \"test\" }
  }")

echo "Response: $response"
echo ""

if [[ $response == *"successful"* ]]; then
    echo -e "${GREEN}✅ SUCCESS! Notification sent successfully!${NC}"
    echo ""
    echo "📱 Check your device for the notification!"
    echo "🔗 Tap it to test deep linking!"
else
    echo -e "${RED}❌ FAILED! Check the response above for errors.${NC}"
    echo ""
    echo "🔍 Common issues:"
    echo "  - Device token not registered"
    echo "  - App not in background"
    echo "  - Notification permissions not granted"
fi

echo ""
echo "🔧 Next steps:"
echo "1. Make sure the app is in the background"
echo "2. Check Xcode console for device token logs"
echo "3. Verify notification permissions are granted" 