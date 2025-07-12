# Push Notification Testing Guide

## Quick Test Checklist

### ✅ Local Notifications (Immediate)
1. **Build and run the app**
2. **Grant notification permissions** when prompted
3. **Navigate to Settings → Notifications**
4. **Tap "Send Test Notification"** (debug builds only)
5. **Verify notification appears** with sound and badge

### ✅ System Integration (Immediate)
1. **Check system notification status** in the app
2. **Verify "System Notifications" shows "Enabled"**
3. **Test "Settings" button** opens iOS Settings
4. **Test "Enable" button** requests permissions

### ✅ Device Token Registration (Immediate)
1. **Check console logs** for device token
2. **Look for**: `Device Token: [64-character hex string]`
3. **Look for**: `Device token successfully sent to backend`

### 🔄 Remote Notifications (After Backend Setup)
1. **Deploy the Supabase function**
2. **Set up APNs configuration**
3. **Test sending via Supabase function**
4. **Verify remote notifications arrive**

## Debug Information

### Console Logs to Look For
```
✅ Device Token: 1234567890abcdef...
✅ Device token successfully sent to backend: 1234567890abcdef...
✅ Push notification sent: ["successful": 1, "failed": 0]
```

### Common Issues

#### Notifications Not Appearing
- Check iOS Settings → Notifications → Snare
- Ensure "Allow Notifications" is enabled
- Check "Sounds" and "Badges" are enabled

#### Device Token Not Logging
- Verify app has proper entitlements
- Check that AppDelegate is properly connected
- Ensure user is authenticated before token registration

#### Backend Errors
- Check Supabase function deployment
- Verify database table exists
- Check environment variables for APNs

## Testing Different Notification Types

### Like Notification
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

### Comment Notification
```swift
try await SupabaseService.shared.sendPushNotification(
    userId: "user-uuid",
    title: "New Comment",
    body: "Someone commented on your review",
    type: "comment",
    data: ["contentId": "review-uuid"],
    badge: 1
)
```

### Follow Notification
```swift
try await SupabaseService.shared.sendPushNotification(
    userId: "user-uuid",
    title: "New Follower",
    body: "Someone started following you",
    type: "follow",
    data: ["followerId": "follower-uuid"],
    badge: 1
)
```

### Message Notification
```swift
try await SupabaseService.shared.sendPushNotification(
    userId: "user-uuid",
    title: "New Message",
    body: "You have a new message",
    type: "message",
    data: ["conversationId": "conversation-uuid"],
    badge: 1
)
```

## Next Steps

1. **Implement notification action handlers** in `PushNotificationService`
2. **Add notification analytics** to track engagement
3. **Set up notification scheduling** for weekly recaps
4. **Implement rich notifications** with images
5. **Add notification preferences** sync with backend 