#!/bin/bash

echo "🔧 Switching to Production APNs Environment"
echo "==========================================="
echo ""

echo "🎯 Current Issue:"
echo "Your app is generating production device tokens"
echo "But your backend might be using sandbox APNs"
echo "This causes BadDeviceToken errors"
echo ""

echo "✅ Solution: Ensure Production APNs Configuration"
echo "================================================"
echo ""

echo "📋 Step 1: Set APNs Environment to Production"
echo "---------------------------------------------"
echo "Setting APNS_ENVIRONMENT to 'production'..."
supabase secrets set APNS_ENVIRONMENT=production
echo ""

echo "📋 Step 2: Redeploy Edge Function"
echo "---------------------------------"
echo "Redeploying with production configuration..."
supabase functions deploy send-push-notification
echo ""

echo "📋 Step 3: Clear Old Device Tokens"
echo "----------------------------------"
echo "Run this SQL in your Supabase dashboard:"
echo ""
echo "DELETE FROM user_device_tokens WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948';"
echo ""

echo "📋 Step 4: Regenerate Device Tokens"
echo "-----------------------------------"
echo "1. Delete the Snare app from your iPhone"
echo "2. In Xcode, build and run the app again"
echo "3. Grant notification permissions when prompted"
echo "4. Log in to the app"
echo "5. Check Xcode console for new device token"
echo ""

echo "🧪 Step 5: Test Production Notifications"
echo "---------------------------------------"
echo "After completing steps 1-4, test with:"
echo ""
echo "./test_production_notifications.sh"
echo ""

echo "✅ Expected Results:"
echo "==================="
echo "• No more BadDeviceToken errors in edge function logs"
echo "• Notifications should appear on your device"
echo "• Edge function should return success response"
echo ""

echo "⚠️ Important Notes:"
echo "=================="
echo "• Production APNs is for production builds"
echo "• Your app entitlements are already set to production"
echo "• Device tokens are environment-specific"
echo "• You'll need new device tokens after switching environments"
echo "" 