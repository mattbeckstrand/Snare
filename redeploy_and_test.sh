#!/bin/bash

echo "🔧 Redeploying Edge Function with New APNS URL"
echo "=============================================="
echo ""

echo "🎯 The Problem:"
echo "You updated the APNS_URL secret, but the edge function"
echo "is still using the old value. We need to redeploy it."
echo ""

echo "📋 Step 1: Redeploy the Edge Function"
echo "====================================="
echo ""

echo "Running: supabase functions deploy send-push-notification"
echo "This will pick up the new APNS_URL secret..."
echo ""

# Check if supabase CLI is available
if command -v supabase &> /dev/null; then
    echo "✅ Supabase CLI found, deploying..."
    supabase functions deploy send-push-notification
else
    echo "❌ Supabase CLI not found"
    echo "Please install it or deploy manually:"
    echo "1. Go to Supabase Dashboard"
    echo "2. Edge Functions → send-push-notification"
    echo "3. Click 'Deploy' or 'Redeploy'"
fi

echo ""
echo "📋 Step 2: Clear Old Device Tokens"
echo "=================================="
echo ""

echo "Run this SQL in your Supabase dashboard:"
echo ""
echo "DELETE FROM user_device_tokens WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948';"
echo ""

echo "📋 Step 3: Regenerate Device Tokens"
echo "==================================="
echo ""

echo "1. Delete the Snare app from your iPhone"
echo "2. In Xcode, build and run the app again"
echo "3. Grant notification permissions when prompted"
echo "4. Log in to the app"
echo "5. Check Xcode console for new device token"
echo ""

echo "🧪 Step 4: Test the New Configuration"
echo "===================================="
echo ""

echo "After completing steps 1-3, test with:"
echo ""

USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "curl -X POST \"https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification\" \\"
echo "  -H \"Content-Type: application/json\" \\"
echo "  -H \"Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc\" \\"
echo "  -d '{"
echo "    \"userId\": \"$USER_ID\","
echo "    \"title\": \"🎉 Sandbox Test!\","
echo "    \"body\": \"Testing with new sandbox APNS URL!\","
echo "    \"type\": \"test\","
echo "    \"data\": { \"type\": \"test\" }"
echo "  }'"
echo ""

echo "✅ Expected Results:"
echo "==================="
echo "• Edge function logs should show: APNS URL: https://api.sandbox.push.apple.com"
echo "• No more BadDeviceToken errors"
echo "• Notifications should appear on your device"
echo ""

echo "🎯 About Your APNs Key:"
echo "======================"
echo "Your APNs key is for production environment - this is PERFECT!"
echo "The same key works for both sandbox and production APNs."
echo "You only need to change the URL, not the key."
echo ""

echo "⚠️ Important Notes:"
echo "=================="
echo "• The edge function needs to be redeployed to pick up secret changes"
echo "• Device tokens are environment-specific (sandbox vs production)"
echo "• You'll need new device tokens after switching to sandbox"
echo "• Your APNs key will work fine with sandbox URL" 