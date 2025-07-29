#!/bin/bash

echo "🧪 Testing Production Push Notifications"
echo "======================================="
echo ""

echo "📱 Make sure the app is in the background (swipe up and away)"
echo ""

echo "🚀 Sending test notification..."
echo ""

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d '{
    "userId": "8e3c4a5a-51ad-4292-bdaa-4ef6820e6948",
    "title": "🎉 Production Test!",
    "body": "Notifications are now working with production APNs!",
    "type": "test",
    "data": { "type": "test" }
  }'

echo ""
echo ""
echo "✅ Expected Results:"
echo "==================="
echo "• No more BadDeviceToken errors in edge function logs"
echo "• Notifications should appear on your device"
echo "• Edge function should return success response"
echo "" 