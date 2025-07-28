#!/bin/bash

echo "🔧 Force Updating to Sandbox APNS"
echo "================================="
echo ""

echo "🎯 The Problem:"
echo "Edge function is still using production APNS URL"
echo "even after you updated the secret. Let's force it to use sandbox."
echo ""

echo "📋 Step 1: Double-Check the Secret"
echo "=================================="
echo "1. Go to https://supabase.com/dashboard"
echo "2. Select your project (azxbkaquruqaqralmiaz)"
echo "3. Settings → Secrets"
echo "4. Find APNS_URL"
echo "5. Make sure it says: https://api.sandbox.push.apple.com"
echo "6. If not, update it and save"
echo ""

echo "📋 Step 2: Force Redeploy Edge Function"
echo "======================================="
echo "Let's redeploy with explicit environment variables:"
echo ""

# Check if supabase CLI is available
if command -v supabase &> /dev/null; then
    echo "✅ Supabase CLI found, redeploying..."
    echo "This will force the edge function to pick up the new secret..."
    supabase functions deploy send-push-notification --no-verify-jwt
else
    echo "❌ Supabase CLI not found"
    echo "Please redeploy manually:"
    echo "1. Go to Supabase Dashboard"
    echo "2. Edge Functions → send-push-notification"
    echo "3. Click 'Redeploy'"
fi

echo ""
echo "📋 Step 3: Clear ALL Device Tokens"
echo "=================================="
echo "Run this SQL in your Supabase dashboard:"
echo ""
echo "DELETE FROM user_device_tokens;"
echo ""

echo "📋 Step 4: Regenerate Device Tokens"
echo "==================================="
echo "1. Delete the Snare app from your iPhone"
echo "2. In Xcode, build and run the app again"
echo "3. Grant notification permissions when prompted"
echo "4. Log in to the app"
echo "5. Check Xcode console for new device token"
echo ""

echo "🧪 Step 5: Test Sandbox Configuration"
echo "===================================="
echo "After completing steps 1-4, test with:"
echo ""

USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "curl -X POST \"https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification\" \\"
echo "  -H \"Content-Type: application/json\" \\"
echo "  -H \"Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc\" \\"
echo "  -d '{"
echo "    \"userId\": \"$USER_ID\","
echo "    \"title\": \"🎉 Sandbox Test!\","
echo "    \"body\": \"Testing with sandbox APNS URL!\","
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

echo "🎯 Alternative: Manual Secret Update"
echo "==================================="
echo "If the above doesn't work, try:"
echo "1. Go to Supabase Dashboard"
echo "2. Settings → Secrets"
echo "3. Delete the APNS_URL secret completely"
echo "4. Add it back with: https://api.sandbox.push.apple.com"
echo "5. Redeploy edge function"
echo ""

echo "⚠️ Important:"
echo "============="
echo "• Make sure you're using a physical device (not simulator)"
echo "• Make sure you grant notification permissions"
echo "• Make sure you're logged in when token is generated" 