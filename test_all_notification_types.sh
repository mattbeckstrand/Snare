#!/bin/bash

# Comprehensive Test Script for All Notification Types with Deep Linking
# This script tests all notification types to ensure they work with proper deep linking

echo "🧪 Testing All Notification Types with Deep Linking"
echo "=================================================="
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    local status=$1
    local message=$2
    case $status in
        "SUCCESS")
            echo -e "${GREEN}✅ $message${NC}"
            ;;
        "ERROR")
            echo -e "${RED}❌ $message${NC}"
            ;;
        "WARNING")
            echo -e "${YELLOW}⚠️  $message${NC}"
            ;;
        "INFO")
            echo -e "${BLUE}ℹ️  $message${NC}"
            ;;
    esac
}

# Function to test a notification type
test_notification_type() {
    local type=$1
    local title=$2
    local body=$3
    local data=$4
    
    print_status "INFO" "Testing $type notification..."
    
    # Create test notification
    local response=$(curl -s -X POST \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $(supabase secrets list | grep SUPABASE_SERVICE_ROLE_KEY | cut -d'=' -f2)" \
        -d "{
            \"userId\": \"$(supabase auth list | grep -o '[a-f0-9-]\{36\}' | head -1)\",
            \"title\": \"$title\",
            \"body\": \"$body\",
            \"type\": \"$type\",
            \"data\": $data,
            \"badge\": 1
        }" \
        "https://$(supabase status | grep 'API URL' | cut -d' ' -f3)/functions/v1/send-push-notification")
    
    if [[ $response == *"successful"* ]]; then
        print_status "SUCCESS" "$type notification sent successfully"
        echo "   Response: $response"
    else
        print_status "ERROR" "$type notification failed"
        echo "   Response: $response"
    fi
    
    echo ""
}

# Check if Supabase is running
if ! supabase status > /dev/null 2>&1; then
    print_status "ERROR" "Supabase is not running. Please start it with 'supabase start'"
    exit 1
fi

# Check if we have a user to test with
USER_ID=$(supabase auth list | grep -o '[a-f0-9-]\{36\}' | head -1)
if [[ -z "$USER_ID" ]]; then
    print_status "ERROR" "No authenticated user found. Please sign in first."
    exit 1
fi

print_status "INFO" "Using user ID: $USER_ID"

# Test 1: Like notification on a review
print_status "INFO" "=== Testing Like Notification on Review ==="
test_notification_type "like" \
    "John liked your review" \
    "They liked your review of 'Midnights' by Taylor Swift" \
    '{
        "review_id": "550e8400-e29b-41d4-a716-446655440000",
        "content_type": "review",
        "content_title": "Midnights",
        "liker_id": "550e8400-e29b-41d4-a716-446655440001",
        "liker_name": "John Doe",
        "liker_avatar_url": "https://example.com/avatar1.jpg"
    }'

# Test 2: Like notification on a comment
print_status "INFO" "=== Testing Like Notification on Comment ==="
test_notification_type "like" \
    "Jane liked your comment" \
    "They liked your comment on a review" \
    '{
        "review_id": "550e8400-e29b-41d4-a716-446655440000",
        "comment_id": "550e8400-e29b-41d4-a716-446655440002",
        "content_type": "review",
        "comment_content": "This album is amazing!",
        "liker_id": "550e8400-e29b-41d4-a716-446655440003",
        "liker_name": "Jane Smith",
        "liker_avatar_url": "https://example.com/avatar2.jpg"
    }'

# Test 3: Comment notification (reply)
print_status "INFO" "=== Testing Comment Notification (Reply) ==="
test_notification_type "comment" \
    "Mike replied to your comment" \
    "They replied: 'I totally agree with you!'" \
    '{
        "review_id": "550e8400-e29b-41d4-a716-446655440000",
        "comment_id": "550e8400-e29b-41d4-a716-446655440004",
        "content_type": "review",
        "comment_content": "I totally agree with you!",
        "commenter_id": "550e8400-e29b-41d4-a716-446655440005",
        "commenter_name": "Mike Johnson",
        "commenter_avatar_url": "https://example.com/avatar3.jpg"
    }'

# Test 4: Comment notification (direct comment on review)
print_status "INFO" "=== Testing Comment Notification (Direct) ==="
test_notification_type "comment" \
    "Sarah commented on your review" \
    "They commented: 'Great review! Thanks for sharing.'" \
    '{
        "review_id": "550e8400-e29b-41d4-a716-446655440000",
        "comment_id": "550e8400-e29b-41d4-a716-446655440006",
        "content_type": "review",
        "comment_content": "Great review! Thanks for sharing.",
        "commenter_id": "550e8400-e29b-41d4-a716-446655440007",
        "commenter_name": "Sarah Wilson",
        "commenter_avatar_url": "https://example.com/avatar4.jpg"
    }'

# Test 5: Follow notification
print_status "INFO" "=== Testing Follow Notification ==="
test_notification_type "follow" \
    "Alex started following you" \
    "They're now following your music journey" \
    '{
        "follower_id": "550e8400-e29b-41d4-a716-446655440008",
        "follower_name": "Alex Brown",
        "follower_avatar_url": "https://example.com/avatar5.jpg"
    }'

# Test 6: Repost notification (review repost)
print_status "INFO" "=== Testing Repost Notification (Review) ==="
test_notification_type "repost" \
    "Emma reposted your review" \
    "They reposted your review of 'Midnights'" \
    '{
        "content_id": "550e8400-e29b-41d4-a716-446655440000",
        "content_type": "review",
        "content_title": "Midnights",
        "reposter_id": "550e8400-e29b-41d4-a716-446655440009",
        "reposter_name": "Emma Davis",
        "reposter_avatar_url": "https://example.com/avatar6.jpg"
    }'

# Test 7: Repost notification (discovery repost)
print_status "INFO" "=== Testing Repost Notification (Discovery) ==="
test_notification_type "repost" \
    "Tom reposted your discovery" \
    "They reposted your discovery of 'New Album'" \
    '{
        "content_id": "550e8400-e29b-41d4-a716-446655440010",
        "content_type": "discovery",
        "content_title": "New Album",
        "reposter_id": "550e8400-e29b-41d4-a716-446655440011",
        "reposter_name": "Tom Wilson",
        "reposter_avatar_url": "https://example.com/avatar7.jpg"
    }'

# Test 8: Repost notification (comment repost)
print_status "INFO" "=== Testing Repost Notification (Comment) ==="
test_notification_type "repost" \
    "Lisa reposted your comment" \
    "They reposted your comment on a review" \
    '{
        "content_id": "550e8400-e29b-41d4-a716-446655440002",
        "content_type": "comment",
        "review_id": "550e8400-e29b-41d4-a716-446655440000",
        "reposter_id": "550e8400-e29b-41d4-a716-446655440012",
        "reposter_name": "Lisa Garcia",
        "reposter_avatar_url": "https://example.com/avatar8.jpg"
    }'

# Test 9: Message notification
print_status "INFO" "=== Testing Message Notification ==="
test_notification_type "message" \
    "You have a new message" \
    "David sent you a message" \
    '{
        "sender_id": "550e8400-e29b-41d4-a716-446655440013",
        "sender_name": "David Lee",
        "sender_avatar_url": "https://example.com/avatar9.jpg"
    }'

# Test 10: Listening activity notification
print_status "INFO" "=== Testing Listening Activity Notification ==="
test_notification_type "listening_activity" \
    "Listening activity update" \
    "You've been listening to a lot of Taylor Swift lately" \
    '{
        "activity_type": "listening_summary",
        "artist_name": "Taylor Swift",
        "play_count": 42
    }'

# Test 11: Like notification on discovery
print_status "INFO" "=== Testing Like Notification on Discovery ==="
test_notification_type "like" \
    "Rachel liked your discovery" \
    "They liked your discovery of 'New Album'" \
    '{
        "review_id": "550e8400-e29b-41d4-a716-446655440010",
        "content_type": "discovery",
        "content_title": "New Album",
        "liker_id": "550e8400-e29b-41d4-a716-446655440014",
        "liker_name": "Rachel Green",
        "liker_avatar_url": "https://example.com/avatar10.jpg"
    }'

# Test 12: Comment notification on discovery
print_status "INFO" "=== Testing Comment Notification on Discovery ==="
test_notification_type "comment" \
    "Chris commented on your discovery" \
    "They commented: 'This is a great find!'" \
    '{
        "review_id": "550e8400-e29b-41d4-a716-446655440010",
        "comment_id": "550e8400-e29b-41d4-a716-446655440015",
        "content_type": "discovery",
        "comment_content": "This is a great find!",
        "commenter_id": "550e8400-e29b-41d4-a716-446655440016",
        "commenter_name": "Chris Martin",
        "commenter_avatar_url": "https://example.com/avatar11.jpg"
    }'

print_status "SUCCESS" "All notification type tests completed!"
echo ""
print_status "INFO" "Next steps:"
echo "1. Check your device for push notifications"
echo "2. Tap on each notification to test deep linking"
echo "3. Verify that each notification navigates to the correct screen"
echo "4. Check the console logs for deep linking debugging information"
echo ""
print_status "INFO" "To view detailed logs, run:"
echo "   tail -f ~/.supabase/logs/edge-functions.log"
