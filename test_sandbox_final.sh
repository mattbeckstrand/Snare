#!/bin/bash

echo "🧪 Final Sandbox APNS Test"
echo "=========================="
echo ""

USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "📱 Testing with sandbox APNS URL..."
echo ""

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🎉 Sandbox Success!\",
    \"body\": \"Notifications are now working with sandbox APNS!\",
    \"type\": \"test\",
    \"data\": { \"type\": \"test\" }
  }"

echo ""
echo ""
echo "📊 Check Results:"
echo "================"
echo ""
echo "✅ Good responses:"
echo "• {\"message\":\"Push notifications sent: X successful, X failed\"}"
echo "• {\"successful\":1,\"failed\":0}"
echo ""
echo "❌ Bad responses:"
echo "• {\"message\":\"No device tokens found for user\"}"
echo "• {\"error\":\"Failed to fetch device tokens\"}"
echo "• {\"error\":\"BadDeviceToken\"}"
echo ""
echo "📱 If you received a notification on your device:"
echo "🎉 SUCCESS! Sandbox APNs is working!"
echo ""
echo "📱 If you didn't receive a notification:"
echo "1. Make sure you completed steps 1-2 (clear tokens, regenerate)"
echo "2. Make sure the app is in the background"
echo "3. Check iOS notification settings"
echo "4. Check edge function logs for errors"
echo ""
echo "🔧 Edge Function Logs Check:"
echo "==========================="
echo "Go to Supabase Dashboard → Edge Functions → send-push-notification → Logs"
echo "Look for:"
echo "• 'APNS URL: https://api.sandbox.push.apple.com'"
echo "• 'Push notifications completed: { successful: 1, failed: 0 }'"
echo "• No 'BadDeviceToken' errors" 