# Notification Testing Guide

This guide will help you test all notification types with proper deep linking functionality.

## Prerequisites

1. **Supabase Running**: Make sure Supabase is started with `supabase start`
2. **User Authenticated**: Sign in to the app to create a user account
3. **Device Token Registered**: The app should have registered a device token for push notifications
4. **APNs Configured**: APNs should be set up for production notifications

## Quick Setup

### 1. Start Supabase
```bash
supabase start
```

### 2. Set up APNs (if not already done)
```bash
./setup_apns_secrets.sh <KEY_ID> <TEAM_ID> <PRIVATE_KEY_FILE> <BUNDLE_ID>
```

### 3. Deploy Edge Functions
```bash
supabase functions deploy send-push-notification
```

## Testing All Notification Types

### Run the Comprehensive Test
```bash
./test_all_notification_types.sh
```

This script will test all 12 notification types:

1. **Like on Review** - Navigates to review detail
2. **Like on Comment** - Navigates to comment detail within review
3. **Comment Reply** - Navigates to comment detail within review
4. **Direct Comment** - Navigates to review detail
5. **Follow** - Navigates to user profile
6. **Repost Review** - Navigates to original review
7. **Repost Discovery** - Navigates to original discovery
8. **Repost Comment** - Navigates to comment detail
9. **Message** - Navigates to messages
10. **Listening Activity** - Navigates to activity feed
11. **Like on Discovery** - Navigates to discovery detail
12. **Comment on Discovery** - Navigates to discovery detail

## Manual Testing

### Test Individual Notification Types

You can also test individual notification types manually:

```bash
# Test like notification
curl -X POST "https://your-project.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_SERVICE_ROLE_KEY" \
  -d '{
    "userId": "USER_ID",
    "title": "John liked your review",
    "body": "They liked your review of Midnights",
    "type": "like",
    "data": {
      "review_id": "550e8400-e29b-41d4-a716-446655440000",
      "content_type": "review",
      "content_title": "Midnights",
      "liker_id": "550e8400-e29b-41d4-a716-446655440001",
      "liker_name": "John Doe"
    }
  }'
```

## Expected Behavior

### Deep Linking Navigation

Each notification type should navigate to the correct screen:

- **Like/Comment on Review**: Opens review detail view
- **Like/Comment on Discovery**: Opens discovery detail view
- **Like/Comment on Comment**: Opens comment detail view within the parent content
- **Follow**: Opens user profile view
- **Repost**: Opens the original content that was reposted
- **Message**: Opens messages view
- **Listening Activity**: Opens activity feed

### Debugging

Check the console logs for detailed debugging information:

```bash
# View edge function logs
tail -f ~/.supabase/logs/edge-functions.log

# View app logs in Xcode console
```

Look for these log patterns:
- `🔔 [Edge Function]` - Edge function processing
- `🔗 [DeepLinkService]` - Deep link processing
- `🔗 [PushNotificationService]` - Push notification handling
- `🔗 [ContentView]` - Navigation handling

## Troubleshooting

### Common Issues

1. **No notifications received**
   - Check if device token is registered
   - Verify APNs configuration
   - Check edge function logs

2. **Deep links not working**
   - Verify URL scheme is registered in Info.plist
   - Check DeepLinkService logs
   - Ensure notification data is properly formatted

3. **Wrong navigation destination**
   - Check notification data structure
   - Verify content_type field is correct
   - Review DeepLinkService destination logic

### Debug Commands

```bash
# Check device tokens
supabase db query "SELECT * FROM user_device_tokens;"

# Check notification data
supabase db query "SELECT * FROM notifications ORDER BY created_at DESC LIMIT 5;"

# Test edge function directly
curl -X POST "https://your-project.supabase.co/functions/v1/send-push-notification" \
  -H "Content-Type: application/json" \
  -d '{"userId": "test", "title": "Test", "body": "Test"}'
```

## Notification Types Reference

### Like Notifications
```json
{
  "type": "like",
  "data": {
    "review_id": "string",
    "content_type": "review|discovery",
    "comment_id": "string (optional)",
    "liker_id": "string",
    "liker_name": "string"
  }
}
```

### Comment Notifications
```json
{
  "type": "comment",
  "data": {
    "review_id": "string",
    "content_type": "review|discovery",
    "comment_id": "string",
    "comment_content": "string",
    "commenter_id": "string",
    "commenter_name": "string"
  }
}
```

### Follow Notifications
```json
{
  "type": "follow",
  "data": {
    "follower_id": "string",
    "follower_name": "string"
  }
}
```

### Repost Notifications
```json
{
  "type": "repost",
  "data": {
    "content_id": "string",
    "content_type": "review|discovery|comment",
    "content_title": "string",
    "reposter_id": "string",
    "reposter_name": "string"
  }
}
```

### Message Notifications
```json
{
  "type": "message",
  "data": {
    "sender_id": "string",
    "sender_name": "string"
  }
}
```

### Listening Activity Notifications
```json
{
  "type": "listening_activity",
  "data": {
    "activity_type": "string",
    "artist_name": "string",
    "play_count": "number"
  }
}
```

## Success Criteria

✅ All notification types send successfully  
✅ Each notification contains proper deep link data  
✅ Tapping notifications navigates to correct screens  
✅ Deep links work for all content types (review, discovery, comment)  
✅ User profiles open correctly for follow notifications  
✅ Messages and activity feed open correctly  
✅ Console logs show proper debugging information  

## Next Steps

After successful testing:

1. **Production Deployment**: Deploy to production environment
2. **User Testing**: Test with real users and real content
3. **Performance Monitoring**: Monitor notification delivery rates
4. **Analytics**: Track deep link usage and user engagement 