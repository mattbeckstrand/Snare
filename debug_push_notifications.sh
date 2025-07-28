#!/bin/bash

# Comprehensive Push Notification Debug Script
# This script helps identify what's causing push notification issues

echo "🔍 Push Notification Debug Checklist"
echo "===================================="
echo ""

# Supabase configuration from Info.plist
PROJECT_URL="azxbkaquruqaqralmiaz"
ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"

echo "✅ Using Supabase project: $PROJECT_URL"
echo ""

echo "🔍 1. BACKEND CONFIGURATION CHECK"
echo "================================"

# Check if APNs secrets are configured
echo "📋 APNs Secrets Status:"
supabase secrets list | grep APNS

echo ""
echo "📋 Service Role Key Status:"
supabase secrets list | grep SUPABASE_SERVICE_ROLE_KEY

echo ""
echo "📋 Edge Function Status:"
curl -s "https://$PROJECT_URL.supabase.co/functions/v1/send-push-notification" \
  -H "Authorization: Bearer $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{"userId": "123e4567-e89b-12d3-a456-426614174000", "title": "Test", "body": "Test"}' | head -c 100

echo ""
echo ""
echo "🔍 2. DATABASE CHECK"
echo "==================="
echo "📋 Run this SQL in Supabase SQL Editor to check device tokens:"
echo ""
echo "SELECT COUNT(*) as total_tokens FROM user_device_tokens;"
echo "SELECT user_id, LEFT(device_token, 20) || '...' as token_preview FROM user_device_tokens LIMIT 5;"
echo ""

echo "🔍 3. iOS APP CONFIGURATION CHECK"
echo "================================"
echo "📋 Check these in your Xcode project:"
echo ""
echo "✅ Entitlements file contains:"
echo "   - com.apple.developer.aps-environment"
echo "   - com.apple.developer.usernotifications.communication"
echo ""
echo "✅ Info.plist contains:"
echo "   - NSUserNotificationUsageDescription"
echo "   - UIBackgroundModes with 'remote-notification'"
echo ""
echo "✅ Bundle Identifier matches:"
echo "   - Debug: com.jackqcook.snare.debug (or similar)"
echo "   - Release: com.jackqcook.snare"
echo ""

echo "🔍 4. APP LOGS CHECK"
echo "==================="
echo "📋 Look for these log messages in your app:"
echo ""
echo "✅ Device token received:"
echo "   '✅ [AppDelegate] Device Token received: [token]'"
echo ""
echo "✅ Token sent to backend:"
echo "   '✅ Device token successfully sent to backend: [token]'"
echo ""
echo "❌ Common error messages:"
echo "   '❌ Failed to register for remote notifications'"
echo "   '❌ Failed to send device token to backend'"
echo ""

echo "🔍 5. TESTING ENVIRONMENT CHECK"
echo "=============================="
echo "📋 Verify these conditions:"
echo ""
echo "✅ Testing on physical device (not simulator)"
echo "✅ App has notification permissions granted"
echo "✅ Background App Refresh is enabled"
echo "✅ Device has internet connection"
echo "✅ App is signed with correct provisioning profile"
echo ""

echo "🔍 6. APNs CONFIGURATION CHECK"
echo "============================="
echo "📋 Verify in Apple Developer Console:"
echo ""
echo "✅ APNs Key is active and not expired"
echo "✅ Key ID: XPG65TL839"
echo "✅ Team ID: ACT2996D3M"
echo "✅ Bundle ID: com.jackqcook.snare"
echo "✅ Environment: Production (or Sandbox for development)"
echo ""

echo "🔍 7. COMMON FAILURE POINTS"
echo "=========================="
echo "📋 Most common issues:"
echo ""
echo "❌ 1. Wrong bundle ID in APNs configuration"
echo "❌ 2. Device token not being stored in database"
echo "❌ 3. App not requesting notification permissions"
echo "❌ 4. Testing on simulator instead of device"
echo "❌ 5. Wrong APNs environment (sandbox vs production)"
echo "❌ 6. Expired or invalid APNs credentials"
echo "❌ 7. Network/firewall blocking APNs"
echo "❌ 8. App background refresh disabled"
echo ""

echo "🔍 8. TESTING STEPS"
echo "=================="
echo "📋 Follow this testing sequence:"
echo ""
echo "1. Clean build and install app on device"
echo "2. Grant notification permissions when prompted"
echo "3. Check app logs for device token registration"
echo "4. Verify token is stored in database"
echo "5. Test push notification with real user ID"
echo "6. Check device receives notification"
echo ""

echo "🎯 NEXT STEPS"
echo "============="
echo ""
echo "1. Run the SQL queries above to check database"
echo "2. Check your app logs for device token messages"
echo "3. Verify all iOS configuration items"
echo "4. Test on a physical device with real user account"
echo "5. If still failing, check the specific error messages"
echo ""
echo "✅ Debug checklist completed!" 