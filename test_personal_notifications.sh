#!/bin/bash

echo "🔔 Personal Notification Testing"
echo "==============================="
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "📱 Step 1: Check Device Token Registration"
echo "------------------------------------------"

# Check if we have device tokens in database
echo "Checking database for device tokens..."
echo "Run this SQL in your Supabase dashboard:"
echo ""
echo "SELECT COUNT(*) as total_tokens FROM user_device_tokens;"
echo ""

echo "📋 Step 2: Test Push Notification Function"
echo "------------------------------------------"

# Test the edge function
echo "Testing push notification edge function..."
if [ -f "test_push_function.sh" ]; then
    ./test_push_function.sh
else
    echo -e "${RED}❌ test_push_function.sh not found${NC}"
fi

echo ""
echo "🔧 Step 3: Manual Device Token Test"
echo "-----------------------------------"

# Create a test script for manual device token testing
cat > test_manual_device_token.sql << 'EOF'
-- Test script to check device tokens for a specific user
-- Replace 'YOUR_USER_ID' with an actual user ID from your auth.users table

-- First, let's see if we have any users
SELECT id, email, created_at 
FROM auth.users 
LIMIT 5;

-- Then check device tokens for a specific user (replace with actual user ID)
-- SELECT * FROM user_device_tokens WHERE user_id = 'YOUR_USER_ID';

-- Check all device tokens
SELECT 
    user_id,
    device_token,
    created_at,
    updated_at
FROM user_device_tokens 
ORDER BY created_at DESC 
LIMIT 10;
EOF

echo "Created test_manual_device_token.sql"
echo "Run this in your Supabase SQL editor to check device tokens"

echo ""
echo "📱 Step 4: iOS App Testing Checklist"
echo "------------------------------------"

echo "1. Connect a physical device (not simulator)"
echo "2. Build and run the app"
echo "3. Grant notification permissions when prompted"
echo "4. Log in to the app"
echo "5. Check Xcode console for these messages:"
echo "   ✅ [AppDelegate] Device Token received and stored: [token]"
echo "   ✅ [PushNotificationService] Device token successfully sent to backend: [token]"
echo ""

echo "🔔 Step 5: Test Different Notification Types"
echo "--------------------------------------------"

# Create test scripts for different notification types
cat > test_review_like_notification.sh << 'EOF'
#!/bin/bash

echo "Testing Review Like Notification"
echo "================================"

# Replace with actual user ID and review ID
USER_ID="123e4567-e89b-12d3-a456-426614174000"
REVIEW_ID="456e7890-e89b-12d3-a456-426614174001"

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"Someone liked your review!\",
    \"body\": \"@username liked your review of Album Name\",
    \"data\": {
      \"type\": \"review_like\",
      \"reviewId\": \"$REVIEW_ID\"
    }
  }"

echo ""
echo "Check your device for the notification!"
EOF

cat > test_new_follower_notification.sh << 'EOF'
#!/bin/bash

echo "Testing New Follower Notification"
echo "================================="

# Replace with actual user ID
USER_ID="123e4567-e89b-12d3-a456-426614174000"

curl -X POST "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc" \
  -d "{
    \"userId\": \"$USER_ID\",
    \"title\": \"New Follower!\",
    \"body\": \"@username started following you\",
    \"data\": {
      \"type\": \"new_follower\",
      \"followerId\": \"456e7890-e89b-12d3-a456-426614174001\"
    }
  }"

echo ""
echo "Check your device for the notification!"
EOF

chmod +x test_review_like_notification.sh
chmod +x test_new_follower_notification.sh

echo "Created test scripts for different notification types:"
echo "• test_review_like_notification.sh"
echo "• test_new_follower_notification.sh"
echo ""

echo "📊 Step 6: Production Setup Checklist"
echo "-------------------------------------"

echo "For the app at large, you need to:"
echo ""
echo "1. ✅ APNs Configuration (DONE)"
echo "   • APNs Key ID: XPG65TL839"
echo "   • Team ID: ACT2996D3M"
echo "   • Bundle ID: com.jackqcook.snare"
echo ""
echo "2. ✅ Supabase Edge Function (DONE)"
echo "   • send-push-notification function deployed"
echo "   • Service role key configured"
echo "   • RLS policies set up"
echo ""
echo "3. ✅ iOS App Configuration (DONE)"
echo "   • Push notification entitlements"
echo "   • Device token registration"
echo "   • Notification permissions"
echo ""
echo "4. 🔄 Integration Points (NEED TO VERIFY)"
echo "   • Review likes trigger notifications"
echo "   • New followers trigger notifications"
echo "   • Comments trigger notifications"
echo "   • Other app events trigger notifications"
echo ""

echo "🎯 Next Steps:"
echo "1. Test on your physical device"
echo "2. Verify device tokens are stored"
echo "3. Test push notifications manually"
echo "4. Integrate notifications into app events"
echo "5. Test with your friend's setup"
echo ""

echo "📝 Quick Test Commands:"
echo "• ./test_push_function.sh - Test basic notification"
echo "• ./test_review_like_notification.sh - Test review like"
echo "• ./test_new_follower_notification.sh - Test new follower"
echo "• Check Supabase dashboard for device tokens" 