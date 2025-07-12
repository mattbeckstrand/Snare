# Push Notifications Setup

This document explains the push notification implementation in the Snare app.

## Overview

The app now has a comprehensive push notification system that includes:

1. **PushNotificationService** - Handles iOS push notification permissions and setup
2. **NotificationSettingsView** - Updated UI for managing notification preferences
3. **System Integration** - Proper integration with iOS notification system
4. **Badge Management** - Automatic badge count updates

## Key Features

### System Permissions
- Automatic permission request with proper error handling
- Real-time status checking
- Direct link to iOS Settings for permission management

### Notification Types
- **New Followers** - When someone follows you
- **New Messages** - Direct messages from other users
- **Friend Activity** - When friends share music or activity
- **Music Recommendations** - Personalized music suggestions
- **Weekly Recap** - Weekly summary of your music activity
- **Likes** - When someone likes your content
- **Comments** - When someone comments on your content
- **Listening Activity** - When friends see your listening activity

### Notification Actions
- **Like Back** - Quick action to like content back
- **Reply** - Text input to reply to comments/messages
- **Follow Back** - Quick action to follow users back

### Badge Management
- Automatic badge count updates based on unread notifications
- Badge clearing when notifications are read
- Integration with the existing NotificationService

## Implementation Details

### PushNotificationService
Located at `Snare/Services/PushNotificationService.swift`

Key methods:
- `requestAuthorization()` - Request notification permissions
- `setupNotificationCategories()` - Setup custom notification actions
- `setBadgeCount(_:)` - Update app badge count
- `clearBadge()` - Clear app badge
- `openNotificationSettings()` - Open iOS Settings

### NotificationSettingsView
Located at `Snare/Views/NotificationSettingsView.swift`

Features:
- Real-time permission status display
- Conditional UI based on authorization status
- Integration with user profile settings
- Test notification button (DEBUG only)

### App Integration
- **SnareApp.swift** - Initializes the service and sets up the delegate
- **AppDelegate** - Handles device token registration for remote notifications
- **Entitlements** - Added necessary notification entitlements

## Usage

### For Users
1. Navigate to Settings → Notifications
2. Tap "Enable Notifications" if not already authorized
3. Configure which notification types you want to receive
4. Use the "Send Test Notification" button (in debug builds) to test

### For Developers
1. The service automatically handles permission requests
2. Badge counts are automatically managed
3. Custom notification actions are available
4. Device tokens are logged for backend integration

## Backend Integration

The app now has complete backend integration for push notifications:

### Database Setup
1. **Device Tokens Table**: Run the `database_setup_push_notifications.sql` script to create the `user_device_tokens` table
2. **Automatic Token Management**: Device tokens are automatically stored and updated when users log in

### Supabase Edge Function
1. **send-push-notification**: Located at `supabase/functions/send-push-notification/`
2. **Deployment**: Deploy using `supabase functions deploy send-push-notification`

### Notification Payload Format
Remote notifications should include:
```json
{
  "aps": {
    "alert": {
      "title": "Notification Title",
      "body": "Notification message"
    },
    "badge": 1,
    "sound": "default",
    "category": "LIKE_CATEGORY"
  },
  "userInfo": {
    "type": "like",
    "userId": "user-uuid",
    "contentId": "content-uuid"
  }
}
```

### Categories
Use the predefined categories for custom actions:
- `LIKE_CATEGORY` - For like notifications
- `COMMENT_CATEGORY` - For comment notifications
- `FOLLOW_CATEGORY` - For follow notifications
- `MESSAGE_CATEGORY` - For message notifications

### Sending Notifications
Use the `SupabaseService.sendPushNotification()` method:
```swift
try await SupabaseService.shared.sendPushNotification(
    userId: "user-uuid",
    title: "New Like",
    body: "Someone liked your review!",
    type: "like",
    data: ["contentId": "review-uuid"],
    badge: 1
)
```

## Complete Setup Guide

### 1. Database Setup
```bash
# Run the SQL script in your Supabase dashboard
psql -h your-project.supabase.co -U postgres -d postgres -f database_setup_push_notifications.sql
```

### 2. Deploy Edge Function
```bash
# Deploy the push notification function
supabase functions deploy send-push-notification
```

### 3. Configure APNs (Apple Push Notification Service)
1. Create an APNs key in Apple Developer Console
2. Add the key to your Supabase project environment variables:
   - `APNS_KEY_ID`
   - `APNS_TEAM_ID` 
   - `APNS_PRIVATE_KEY`
   - `APNS_BUNDLE_ID`

### 4. Update Entitlements
Ensure your app has the `aps-environment` entitlement set to `development` or `production`.

### 5. Test the Implementation
1. Build and run the app
2. Grant notification permissions when prompted
3. Check the console for device token logs
4. Use the "Send Test Notification" button in debug builds

## Testing

### Local Notifications
- Use the "Send Test Notification" button in debug builds
- Test notification actions by tapping on notifications

### Remote Notifications
- Use tools like Push Notification Tester or your backend
- Test with different notification categories
- Verify badge count updates

## Troubleshooting

### Common Issues
1. **Notifications not showing**: Check system permissions in iOS Settings
2. **Badge not updating**: Verify NotificationService integration
3. **Actions not working**: Check notification category setup

### Debug Steps
1. Check console for device token logs
2. Verify notification permissions in Settings
3. Test with local notifications first
4. Check entitlements configuration

## Future Enhancements

- [ ] Remote notification server integration
- [ ] Notification scheduling
- [ ] Rich notifications with images
- [ ] Notification grouping improvements
- [ ] Custom notification sounds
- [ ] Notification analytics 