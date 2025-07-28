#!/bin/bash

echo "🔍 Troubleshooting Push Notifications Not Showing"
echo "================================================"
echo ""

echo "📱 Step 1: Check iOS Notification Settings"
echo "------------------------------------------"
echo "1. Go to iPhone Settings → Notifications"
echo "2. Find your app (Snare)"
echo "3. Make sure these are ON:"
echo "   ✅ Allow Notifications"
echo "   ✅ Lock Screen"
echo "   ✅ Notification Center"
echo "   ✅ Banners"
echo "   ✅ Sounds"
echo "   ✅ Badges"
echo ""

echo "🔔 Step 2: Check App Notification Permissions"
echo "---------------------------------------------"
echo "1. Open your Snare app"
echo "2. Go to Settings → Notifications (if available)"
echo "3. Make sure notifications are enabled"
echo "4. Check if you're logged in to the app"
echo ""

echo "📊 Step 3: Check Database Status"
echo "--------------------------------"
echo "Run this SQL in your Supabase dashboard:"
echo ""
echo "SELECT user_id, device_token, created_at FROM user_device_tokens WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948';"
echo ""

echo "🧪 Step 4: Test with Different Notification Type"
echo "------------------------------------------------"

USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "Testing with a simple notification..."
curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🔔 Test Notification\",
    \"body\": \"Can you see this notification?\",
    \"type\": \"test\",
    \"data\": { \"type\": \"test\" }
  }"

echo ""
echo ""

echo "🔧 Step 5: Check Edge Function Logs"
echo "-----------------------------------"
echo "1. Go to Supabase Dashboard"
echo "2. Navigate to Edge Functions"
echo "3. Click on 'send-push-notification'"
echo "4. Click on 'Logs' tab"
echo "5. Look for these messages:"
echo "   • 'Fetching device tokens for user: $USER_ID'"
echo "   • 'Found device tokens: X'"
echo "   • 'Sending push notifications to X devices'"
echo "   • 'Push notifications completed: X successful, X failed'"
echo ""

echo "📱 Step 6: Test App-Generated Notifications"
echo "-------------------------------------------"
echo "Try these actions in your app:"
echo "1. Create a test review"
echo "2. Like your own review"
echo "3. Comment on your review"
echo "4. Check if you receive notifications for these actions"
echo ""

echo "🔍 Step 7: Common Issues and Solutions"
echo "--------------------------------------"
echo ""
echo "❌ Issue: Notifications not showing"
echo "   Possible causes:"
echo "   • iOS notification settings disabled"
echo "   • App not in foreground when testing"
echo "   • Do Not Disturb mode enabled"
echo "   • Focus mode blocking notifications"
echo "   • Device token not properly stored"
echo "   • APNs configuration issue"
echo ""
echo "✅ Solutions:"
echo "   • Check iOS notification settings"
echo "   • Put app in background, then test"
echo "   • Disable Do Not Disturb"
echo "   • Check Focus mode settings"
echo "   • Verify device token in database"
echo "   • Check edge function logs"
echo ""

echo "🎯 Step 8: Quick Test Checklist"
echo "-------------------------------"
echo "□ iOS notifications enabled for Snare app"
echo "□ App is in background (not foreground)"
echo "□ Do Not Disturb is OFF"
echo "□ Focus mode is not blocking notifications"
echo "□ Device token exists in database"
echo "□ Edge function logs show successful delivery"
echo "□ Test notification sent successfully"
echo ""

echo "📞 If still not working:"
echo "1. Check edge function logs for errors"
echo "2. Verify APNs configuration in Supabase"
echo "3. Test with a different device"
echo "4. Check if notifications work for app-generated events" 