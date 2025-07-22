# Remote Push Notifications Setup Guide

## 🎯 **What We've Built**

Your Snare app now has a complete remote push notification system that will notify users when:

- ✅ **Someone likes their review** - "John liked your review"
- ✅ **Someone likes their discovery** - "Sarah liked your discovery" 
- ✅ **Someone likes their comment** - "Mike liked your comment"
- ✅ **Someone comments on their review** - "Alex commented on your review"
- ✅ **Someone comments on their discovery** - "Emma commented on your discovery"
- ✅ **Someone follows them** - "Tom started following you"
- ✅ **Someone reposts their content** - "Lisa reposted your review"

## 🔧 **What's Been Implemented**

### **1. SocialNotificationService**
- Central service for sending all social interaction notifications
- Respects user notification preferences
- Handles badge count management
- Provides rich notification data for deep linking

### **2. Notification Triggers**
- **Review Likes**: `SupabaseService.likeReview()` → Push notification
- **Discovery Likes**: `DiscoveryService.likeDiscovery()` → Push notification  
- **Comment Likes**: `CommentLikeService.likeComment()` → Push notification
- **Review Comments**: `CommentService.addComment()` → Push notification
- **Discovery Comments**: `DiscoveryCommentService.addComment()` → Push notification
- **Follows**: `RelationshipService.follow()` → Push notification

### **3. User Preferences**
- Users can control which notifications they receive in Settings
- **Likes**: Toggle on/off
- **Comments**: Toggle on/off  
- **Follows**: Always enabled
- **Messages**: Toggle on/off

## 🚀 **Next Steps to Enable Remote Notifications**

### **Step 1: Fix APNs Configuration**

The error you're seeing (`no valid "aps-environment" entitlement`) means we need to properly configure Apple Push Notification Service.

**Option A: Development Setup (Quick Test)**
1. Open Xcode
2. Select your project → Signing & Capabilities
3. Add "Push Notifications" capability
4. Ensure "aps-environment" is set to "development" in entitlements

**Option B: Production Setup (App Store)**
1. Create APNs key in Apple Developer Console
2. Download the `.p8` file
3. Set up environment variables in Supabase:
   ```bash
   supabase secrets set APNS_KEY_ID=your_key_id
   supabase secrets set APNS_TEAM_ID=your_team_id  
   supabase secrets set APNS_PRIVATE_KEY=your_private_key_content
   supabase secrets set APNS_BUNDLE_ID=com.yourcompany.snare
   ```

### **Step 2: Deploy Edge Function**

```bash
cd supabase/functions/send-push-notification
supabase functions deploy send-push-notification
```

### **Step 3: Test the System**

1. **Test with two devices/users**:
   - User A: Like User B's review
   - User B: Should receive push notification

2. **Check console logs**:
   ```
   ✅ [SocialNotificationService] Push notification sent: John liked your review
   ```

3. **Verify notification settings**:
   - Go to Settings → Notifications
   - Toggle different notification types
   - Test that preferences are respected

## 📱 **How It Works**

### **User Flow:**
1. User A likes User B's review
2. `SocialNotificationService` checks User B's notification preferences
3. If enabled, sends push notification via Supabase Edge Function
4. Apple delivers notification to User B's device
5. User B taps notification → Opens app to the specific review

### **Notification Data:**
```json
{
  "type": "like",
  "contentType": "review", 
  "contentId": "review-uuid",
  "likerName": "John",
  "deepLink": "snare://review/review-uuid"
}
```

## 🔔 **Notification Types & Messages**

| Action | Message | Deep Link |
|--------|---------|-----------|
| Like Review | "John liked your review" | Opens review |
| Like Discovery | "Sarah liked your discovery" | Opens discovery |
| Like Comment | "Mike liked your comment" | Opens comment thread |
| Comment on Review | "Alex commented: Great review!" | Opens review comments |
| Comment on Discovery | "Emma commented: Love this!" | Opens discovery comments |
| Follow | "Tom started following you" | Opens Tom's profile |
| Repost | "Lisa reposted your review" | Opens repost |

## 🎛️ **User Control**

Users can manage notifications in **Settings → Notifications**:

- **Push Notifications**: Master toggle
- **Likes**: Control like notifications
- **Comments**: Control comment notifications  
- **Follows**: Always enabled (can't disable)
- **Messages**: Control message notifications

## 🐛 **Troubleshooting**

### **Notifications Not Appearing:**
1. Check device token registration: `App registered for remote notifications: true`
2. Verify APNs configuration in Xcode
3. Check Supabase Edge Function logs
4. Ensure user has granted notification permissions

### **Wrong Notification Content:**
1. Check `SocialNotificationService` logs
2. Verify user profile data (display name, username)
3. Check notification preferences in database

### **Badge Count Issues:**
1. Check `getUnreadNotificationCount()` method
2. Verify notifications table structure
3. Ensure badge clearing on app open

## 📊 **Monitoring**

### **Key Metrics to Track:**
- Push notification delivery rate
- User engagement with notifications
- Notification preference adoption
- Deep link success rate

### **Logs to Monitor:**
```
✅ [SocialNotificationService] Push notification sent: John liked your review
❌ [SocialNotificationService] Failed to send push notification: User not found
🔔 [SocialNotificationService] Notifications disabled for user 123, type like
```

## 🎉 **You're Ready!**

Your app now has a complete social notification system that will:
- ✅ Automatically notify users of social interactions
- ✅ Respect user preferences
- ✅ Provide rich notification content
- ✅ Support deep linking to specific content
- ✅ Handle badge counts properly

The next step is to fix the APNs configuration and test with real devices! 