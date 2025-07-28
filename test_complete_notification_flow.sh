#!/bin/bash

echo "🔔 Complete Push Notification Flow Test"
echo "======================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo "📱 Step 1: Device Token Registration Test"
echo "------------------------------------------"

echo "1. Connect your iPhone (not simulator)"
echo "2. Build and run the app"
echo "3. Grant notification permissions when prompted"
echo "4. Log in to the app"
echo "5. Check Xcode console for these messages:"
echo "   ${GREEN}✅ [AppDelegate] Device Token received and stored: [token]${NC}"
echo "   ${GREEN}✅ [PushNotificationService] Device token successfully sent to backend: [token]${NC}"
echo ""

echo "📊 Step 2: Database Verification"
echo "--------------------------------"

echo "Run these SQL queries in your Supabase dashboard:"
echo ""
echo "${YELLOW}-- Check if device tokens are being stored${NC}"
echo "SELECT COUNT(*) as total_tokens FROM user_device_tokens;"
echo ""
echo "${YELLOW}-- Check your specific device token${NC}"
echo "SELECT user_id, device_token, created_at FROM user_device_tokens ORDER BY created_at DESC LIMIT 5;"
echo ""

echo "🧪 Step 3: Edge Function Test"
echo "-----------------------------"

echo "Test the edge function with a real user ID:"
echo ""
echo "${YELLOW}1. Get your user ID:${NC}"
echo "SELECT id, email FROM auth.users WHERE email = 'your-email@example.com';"
echo ""
echo "${YELLOW}2. Test push notification:${NC}"
echo "USER_ID='YOUR_USER_ID_FROM_STEP_1'"
echo "curl -X POST \"https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification\" \\"
echo "  -H \"Content-Type: application/json\" \\"
echo "  -H \"Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc\" \\"
echo "  -d \"{"
echo "    \\\"userId\\\": \\\"\$USER_ID\\\","
echo "    \\\"title\\\": \\\"🎉 Push Notifications Working!\\\","
echo "    \\\"body\\\": \\\"Your app's push notification system is fully functional!\\\","
echo "    \\\"type\\\": \\\"test\\\","
echo "    \\\"data\\\": {"
echo "      \\\"type\\\": \\\"test\\\","
echo "      \\\"message\\\": \\\"This confirms push notifications work for all users\\\""
echo "    }"
echo "  }\""
echo ""

echo "🎯 Step 4: App Integration Test"
echo "------------------------------"

echo "Test the actual app features that trigger notifications:"
echo ""
echo "${YELLOW}1. Create a test review${NC}"
echo "   • Add a review to any album/song"
echo "   • This will be used for testing likes/comments"
echo ""
echo "${YELLOW}2. Test review like notification${NC}"
echo "   • Like your own review (or have someone else like it)"
echo "   • Should trigger: 'Someone liked your review'"
echo ""
echo "${YELLOW}3. Test comment notification${NC}"
echo "   • Comment on your own review"
echo "   • Should trigger: 'Someone commented on your review'"
echo ""
echo "${YELLOW}4. Test discovery like notification${NC}"
echo "   • Create a discovery and like it"
echo "   • Should trigger: 'Someone liked your discovery'"
echo ""

echo "🔧 Step 5: Manual Notification Test"
echo "-----------------------------------"

# Create a comprehensive test script
cat > test_all_notification_types.sh << 'EOF'
#!/bin/bash

echo "🧪 Testing All Notification Types"
echo "================================"

# Replace with your actual user ID
USER_ID="YOUR_USER_ID_HERE"

if [ "$USER_ID" = "YOUR_USER_ID_HERE" ]; then
    echo "❌ Please replace YOUR_USER_ID_HERE with your actual user ID"
    echo "   Run: SELECT id FROM auth.users WHERE email = 'your-email@example.com';"
    exit 1
fi

echo "Testing with user ID: $USER_ID"
echo ""

# Test 1: Basic notification
echo "📱 Test 1: Basic Notification"
curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"🎉 Basic Notification Test\",
    \"body\": \"This confirms basic push notifications work!\",
    \"type\": \"test\",
    \"data\": { \"type\": \"test\" }
  }"
echo ""
sleep 3

# Test 2: Review like notification
echo "❤️ Test 2: Review Like Notification"
curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"❤️ Someone liked your review!\",
    \"body\": \"@testuser liked your review of Test Album\",
    \"type\": \"like\",
    \"data\": {
      \"type\": \"like\",
      \"contentType\": \"review\",
      \"contentId\": \"test-review-123\",
      \"likerName\": \"@testuser\"
    }
  }"
echo ""
sleep 3

# Test 3: Comment notification
echo "💬 Test 3: Comment Notification"
curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"💬 Someone commented on your review!\",
    \"body\": \"@testuser: Great review! Love this album.\",
    \"type\": \"comment\",
    \"data\": {
      \"type\": \"comment\",
      \"contentType\": \"review\",
      \"contentId\": \"test-review-123\",
      \"commentId\": \"test-comment-456\",
      \"commenterName\": \"@testuser\"
    }
  }"
echo ""
sleep 3

# Test 4: Follow notification
echo "👥 Test 4: Follow Notification"
curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"👥 New Follower!\",
    \"body\": \"@testuser started following you\",
    \"type\": \"follow\",
    \"data\": {
      \"type\": \"follow\",
      \"followerId\": \"test-follower-789\",
      \"followerName\": \"@testuser\"
    }
  }"
echo ""

echo "✅ All notification types tested!"
echo "Check your device for the notifications."
echo ""
echo "If you received all 4 notifications, your push notification system"
echo "is working correctly for all users!"
EOF

chmod +x test_all_notification_types.sh

echo "Created test_all_notification_types.sh"
echo "Run this script after replacing YOUR_USER_ID_HERE with your actual user ID"
echo ""

echo "📋 Step 6: Success Criteria"
echo "---------------------------"

echo "Your push notification system is working for all users if:"
echo ""
echo "✅ Device tokens are stored in database"
echo "✅ Edge function responds successfully"
echo "✅ You receive test notifications on your device"
echo "✅ App-generated notifications work (likes, comments, etc.)"
echo "✅ Notifications open the correct content when tapped"
echo ""

echo "🎯 Quick Verification Commands:"
echo "• ./test_all_notification_types.sh - Test all notification types"
echo "• Check Supabase dashboard for device tokens"
echo "• Test app features that trigger notifications"
echo ""

echo "🚀 Once this works for you, it will work for ALL users!"
echo "The same system handles notifications for every user in your app." 