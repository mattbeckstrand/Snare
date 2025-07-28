#!/bin/bash

echo "🧪 Testing After App Rebuild"
echo "============================"
echo ""

USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "📱 Testing notifications with new device tokens..."
echo ""

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🎉 Rebuild Success!\",
    \"body\": \"Notifications working after app rebuild!\",
    \"type\": \"test\",
    \"data\": { \"type\": \"test\" }
  }"

echo ""
echo ""
echo "📊 Check Results:"
echo "================"
echo ""
echo "✅ Good response:"
echo "• {\"message\":\"Push notifications sent: 1 successful, 0 failed\"}"
echo ""
echo "❌ Bad response:"
echo "• {\"message\":\"No device tokens found for user\"}"
echo ""
echo "📱 If you received a notification:"
echo "🎉 SUCCESS! Everything is working!"
echo ""
echo "📱 If you didn't receive a notification:"
echo "1. Check if the app is in the background"
echo "2. Check iOS notification settings"
echo "3. Check edge function logs for errors" 