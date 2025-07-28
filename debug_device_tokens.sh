#!/bin/bash

echo "🔍 Debugging Device Token Issue"
echo "==============================="
echo ""

USER_ID="8e3c4a5a-51ad-4292-bdaa-4ef6820e6948"

echo "📊 Step 1: Check device tokens in database"
echo "Run this SQL in your Supabase dashboard:"
echo ""
echo "SELECT user_id, device_token, created_at FROM user_device_tokens WHERE user_id = '$USER_ID';"
echo ""

echo "📊 Step 2: Check all device tokens"
echo "Run this SQL to see all device tokens:"
echo ""
echo "SELECT user_id, device_token, created_at FROM user_device_tokens ORDER BY created_at DESC;"
echo ""

echo "🧪 Step 3: Test single notification with debugging"
echo "Testing edge function with detailed logging..."
echo ""

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🔍 Debug Test\",
    \"body\": \"Testing device token lookup\",
    \"type\": \"debug\",
    \"data\": { \"type\": \"debug\" }
  }"

echo ""
echo ""
echo "📋 Step 4: Check edge function logs"
echo "Go to your Supabase dashboard → Edge Functions → send-push-notification → Logs"
echo "Look for these messages:"
echo "• 'Fetching device tokens for user: $USER_ID'"
echo "• 'Database query result:'"
echo "• 'Found device tokens: X'"
echo ""

echo "🎯 Possible Issues:"
echo "1. Device tokens not stored with correct user_id"
echo "2. RLS policies blocking access"
echo "3. Database connection issues"
echo "4. Timing issue with token storage"
echo ""

echo "✅ If the first notification worked, the system is functional!"
echo "The issue might be with subsequent requests or database queries." 