# Complete Push Notifications Setup Guide

## Overview

This guide will help you set up push notifications for the Snare app. The implementation includes both local and remote notifications with custom actions and deep linking.

## ✅ What's Been Implemented

### 1. Local Notifications
- ✅ Notification permissions handling
- ✅ Custom notification categories with actions
- ✅ Badge management
- ✅ Test notification functionality

### 2. Remote Notifications
- ✅ Device token registration and storage
- ✅ Supabase Edge Function for sending notifications
- ✅ Database integration
- ✅ Push notification service integration

### 3. UI Components
- ✅ Notification settings view
- ✅ Real-time notification display
- ✅ Deep linking support
- ✅ Badge count updates

## 🚀 Setup Instructions

### Step 1: Database Setup

1. **Run the database setup script**:
   ```bash
   # Copy the contents of database_setup_push_notifications.sql
   # and run it in your Supabase SQL editor
   ```

2. **Verify the tables are created**:
   ```sql
   -- Check if user_device_tokens table exists
   SELECT * FROM information_schema.tables 
   WHERE table_name = 'user_device_tokens';
   ```

### Step 2: Deploy Supabase Edge Function

1. **Deploy the push notification function**:
   ```bash
   cd supabase/functions/send-push-notification
   supabase functions deploy send-push-notification
   ```

2. **Set environment variables** (optional for development):
   ```bash
   # For production, set these in your Supabase dashboard
   supabase secrets set APNS_KEY_ID=your_key_id
   supabase secrets set APNS_TEAM_ID=your_team_id
   supabase secrets set APNS_PRIVATE_KEY=your_private_key
   supabase secrets set APNS_BUNDLE_ID=your_bundle_id
   ```

### Step 3: Apple Developer Setup (Production)

1. **Create APNs Key**:
   - Go to Apple Developer Console → Certificates, Identifiers & Profiles
   - Create a new APNs Authentication Key
   - Download the .p8 file
   - Note the Key ID and Team ID

2. **Configure Bundle ID**:
   - Ensure your app's Bundle ID is registered
   - Enable Push Notifications capability

3. **Set Environment Variables**:
   ```bash
   # In your Supabase dashboard, set these secrets:
   APNS_KEY_ID=your_key_id
   APNS_TEAM_ID=your_team_id
   APNS_PRIVATE_KEY=your_private_key_content
   APNS_BUNDLE_ID=your.bundle.identifier
   ```

### Step 4: Xcode Configuration

1. **Verify Entitlements**:
   - Open `Snare/Snare.entitlements`
   - Ensure `aps-environment` is set to `development` or `production`

2. **Check Info.plist**:
   - Ensure your Bundle ID matches the one in Apple Developer Console
   - Verify URL schemes are configured for deep linking

### Step 5: Test the Implementation

1. **Build and run the app**:
   ```bash
   # Build the app
   xcodebuild -scheme Snare -destination 'platform=iOS Simulator,name=iPhone 15'
   ```

2. **Test local notifications**:
   - Grant notification permissions when prompted
   - Navigate to Settings → Notifications
   - Tap "Send Test Notification" (debug builds only)

3. **Test device token registration**:
   - Check console logs for device token
   - Verify token is stored in database

4. **Test remote notifications**:
   ```sql
   -- Run this in Supabase SQL editor (replace YOUR_USER_ID)
   SELECT send_push_notification(
       'YOUR_USER_ID'::UUID,
       'Test Remote Notification',
       'This is a test remote notification!',
       'test',
       '{"test": true}'::jsonb,
       1
   );
   ```

## 🔧 Configuration Details

### Notification Categories

The app supports these notification categories with custom actions:

- **LIKE_CATEGORY**: "Like Back" action
- **COMMENT_CATEGORY**: "Reply" action with text input
- **FOLLOW_CATEGORY**: "Follow Back" action
- **MESSAGE_CATEGORY**: "Reply" action with text input

### Deep Linking

Notifications support deep linking to specific content:

- **Like notifications**: Navigate to the liked review
- **Comment notifications**: Navigate to comment thread
- **Follow notifications**: Navigate to user profile
- **Repost notifications**: Navigate to original content

### Badge Management

- Badge count is automatically updated based on unread notifications
- Badge is cleared when notifications are opened
- Badge count is included in push notification payloads

## 🐛 Troubleshooting

### Common Issues

1. **Notifications not appearing**:
   - Check iOS Settings → Notifications → Snare
   - Verify permissions are granted
   - Check console for device token logs

2. **Device token not registering**:
   - Verify entitlements configuration
   - Check AppDelegate implementation
   - Ensure user is authenticated before token registration

3. **Push notifications not working**:
   - Check Supabase function deployment
   - Verify environment variables
   - Check APNs configuration (production only)

4. **Database errors**:
   - Run the database setup script
   - Check RLS policies
   - Verify table structure

### Debug Steps

1. **Check console logs**:
   ```
   ✅ Device Token: [64-character hex string]
   ✅ Device token successfully sent to backend
   ✅ Push notification sent: ["successful": 1, "failed": 0]
   ```

2. **Verify database**:
   ```sql
   -- Check device tokens
   SELECT * FROM user_device_tokens;
   
   -- Check notifications
   SELECT * FROM notifications ORDER BY created_at DESC LIMIT 10;
   ```

3. **Test edge function**:
   ```bash
   # Test the function locally
   supabase functions serve send-push-notification
   ```

## 📱 Usage Examples

### Sending Notifications from Code

```swift
// Send a like notification
try await SupabaseService.shared.sendPushNotification(
    userId: "user-uuid",
    title: "New Like",
    body: "Someone liked your review!",
    type: "like",
    data: ["reviewId": "review-uuid"],
    badge: 1
)

// Send a comment notification
try await SupabaseService.shared.sendPushNotification(
    userId: "user-uuid",
    title: "New Comment",
    body: "Someone commented on your review!",
    type: "comment",
    data: ["reviewId": "review-uuid", "commentId": "comment-uuid"],
    badge: 1
)
```

### Testing Different Notification Types

```sql
-- Test like notification
SELECT send_push_notification(
    'user-uuid'::UUID,
    'New Like',
    'Someone liked your review!',
    'like',
    '{"reviewId": "review-uuid"}'::jsonb,
    1
);

-- Test comment notification
SELECT send_push_notification(
    'user-uuid'::UUID,
    'New Comment',
    'Someone commented on your review!',
    'comment',
    '{"reviewId": "review-uuid", "commentId": "comment-uuid"}'::jsonb,
    1
);
```

## 🔄 Next Steps

1. **Production APNs Setup**: Configure APNs for production deployment
2. **Notification Analytics**: Track notification engagement
3. **Rich Notifications**: Add images and custom UI to notifications
4. **Notification Scheduling**: Implement scheduled notifications
5. **A/B Testing**: Test different notification strategies

## 📚 Additional Resources

- [Apple Push Notification Service Documentation](https://developer.apple.com/documentation/usernotifications)
- [Supabase Edge Functions Documentation](https://supabase.com/docs/guides/functions)
- [iOS Notification Best Practices](https://developer.apple.com/design/human-interface-guidelines/ios/user-interaction/notifications/)

## 🆘 Support

If you encounter issues:

1. Check the troubleshooting section above
2. Review console logs for error messages
3. Verify all configuration steps are completed
4. Test with local notifications first
5. Check Supabase function logs for backend errors 