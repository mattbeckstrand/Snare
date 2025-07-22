# Push Notification Testing Guide

## 🎯 Overview

This guide will help you test push notifications in your Snare app step by step. We'll test both local and remote notifications to ensure everything is working properly.

## 📋 Prerequisites

Before testing, make sure you have:

1. ✅ **Xcode Project** - Your Snare app project
2. ✅ **Supabase Project** - Database and edge functions set up
3. ✅ **iOS Device or Simulator** - For testing notifications
4. ✅ **Apple Developer Account** - For APNs configuration (production)

## 🚀 Step-by-Step Testing Process

### Phase 1: Local Notifications (Immediate Testing)

#### Step 1.1: Build and Run the App
```bash
# Build the app
xcodebuild -scheme Snare -destination 'platform=iOS Simulator,name=iPhone 15'

# Or use Xcode to build and run
```

#### Step 1.2: Grant Notification Permissions
1. **Launch the app**
2. **When prompted**, tap "Allow" for notifications
3. **Verify in Settings**: Go to iOS Settings → Notifications → Snare
   - Ensure "Allow Notifications" is enabled
   - Ensure "Sounds" and "Badges" are enabled

#### Step 1.3: Test Local Notifications
1. **Navigate to Settings → Notifications** in your app
2. **Tap "Send Test Notification"** (debug builds only)
3. **Verify the notification appears** with:
   - ✅ Sound plays
   - ✅ Badge appears on app icon
   - ✅ Notification shows in notification center

**Expected Console Logs:**
```
🔔 [PushNotificationService] Sending test notification...
🔔 [PushNotificationService] Test notification scheduled
✅ [PushNotificationService] Local notification scheduled successfully
```

### Phase 2: Device Token Registration

#### Step 2.1: Check Device Token Registration
1. **Check console logs** for device token
2. **Look for these logs:**
```
✅ [AppDelegate] Device Token received: [64-character hex string]
✅ Device token successfully sent to backend: [64-character hex string]
```

#### Step 2.2: Verify Database Storage
1. **Open your Supabase dashboard**
2. **Go to Table Editor → user_device_tokens**
3. **Check if your device token is stored:**
```sql
SELECT * FROM user_device_tokens 
WHERE user_id = 'your-user-id'::UUID;
```

### Phase 3: Database Setup Verification

#### Step 3.1: Run Database Setup Script
1. **Open Supabase SQL Editor**
2. **Run the safe setup script:**
```sql
-- Copy and paste the contents of database_setup_push_notifications_safe.sql
```

#### Step 3.2: Verify Tables and Functions
1. **Check if tables exist:**
```sql
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('user_device_tokens', 'notifications');
```

2. **Check if functions exist:**
```sql
SELECT routine_name FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name IN ('send_push_notification', 'get_user_device_tokens');
```

### Phase 4: Edge Function Deployment

#### Step 4.1: Deploy the Edge Function
```bash
# Navigate to your project directory
cd /path/to/your/Snare/project

# Deploy the push notification function
cd supabase/functions/send-push-notification
supabase functions deploy send-push-notification
```

#### Step 4.2: Verify Deployment
1. **Check Supabase Dashboard → Edge Functions**
2. **Verify `send-push-notification` is deployed**
3. **Check function logs for any errors**

### Phase 5: Remote Notification Testing

#### Step 5.1: Find Your User ID
1. **Open Supabase SQL Editor**
2. **Run `find_user_id.sql` to find your user ID**
3. **Note your user ID (UUID format)**

#### Step 5.2: Use the Comprehensive Test Script
1. **Copy the contents of `test_push_notifications_comprehensive.sql`**
2. **Replace `'YOUR_USER_ID'` with your actual user ID (from step 5.1)**
3. **Run the script step by step**

#### Step 5.2: Test Different Notification Types
Run these SQL commands one by one (replace `YOUR_USER_ID` with your actual user ID):

```sql
-- Test basic push notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,
    '🧪 Test Push Notification',
    'This is a test push notification!',
    'test',
    '{"test": true}'::jsonb,
    1
);

-- Test like notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,
    '❤️ New Like',
    'Someone liked your review!',
    'like',
    '{"type": "like", "contentId": "test-123"}'::jsonb,
    2
);

-- Test comment notification
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,
    '💬 New Comment',
    'Someone commented on your review!',
    'comment',
    '{"type": "comment", "contentId": "test-123"}'::jsonb,
    3
);
```

### Phase 6: Swift App Testing

#### Step 6.1: Add Test View to Your App
1. **Add the test view to any screen in your app:**
```swift
// In any view, add this for testing
PushNotificationTestView()
```

2. **Or create a dedicated test screen:**
```swift
struct TestScreen: View {
    var body: some View {
        PushNotificationTestView()
    }
}
```

#### Step 6.2: Run Comprehensive Tests
1. **Tap "Check Device Token"** - Verify registration
2. **Tap "Test Local Notification"** - Test local notifications
3. **Tap "Test Push Notification"** - Test remote notifications
4. **Tap "Check System Status"** - Verify system configuration

### Phase 7: Production APNs Setup (Optional)

#### Step 7.1: Create APNs Key
1. **Go to Apple Developer Console**
2. **Navigate to Certificates, Identifiers & Profiles**
3. **Create a new APNs Authentication Key**
4. **Download the .p8 file**
5. **Note the Key ID and Team ID**

#### Step 7.2: Configure Supabase Secrets
```bash
# Use the setup script
./setup_apns_secrets.sh KEY_ID TEAM_ID /path/to/AuthKey_KEY_ID.p8 com.yourcompany.snare

# Or manually set secrets
supabase secrets set APNS_KEY_ID=your_key_id
supabase secrets set APNS_TEAM_ID=your_team_id
supabase secrets set APNS_PRIVATE_KEY="$(cat /path/to/AuthKey_KEY_ID.p8)"
supabase secrets set APNS_BUNDLE_ID=com.yourcompany.snare
```

#### Step 7.3: Update Entitlements for Production
```xml
<!-- In Snare.entitlements -->
<key>aps-environment</key>
<string>production</string>
```

## 🔍 Troubleshooting

### Common Issues and Solutions

#### Issue 1: Notifications Not Appearing
**Symptoms:** No notifications show up
**Solutions:**
1. Check iOS Settings → Notifications → Snare
2. Ensure permissions are granted
3. Check console for device token logs
4. Verify app is not in foreground (notifications don't show when app is active)

#### Issue 2: Device Token Not Logging
**Symptoms:** No device token in console
**Solutions:**
1. Check entitlements file has `aps-environment`
2. Verify AppDelegate is properly connected
3. Ensure user is authenticated before token registration
4. Check Xcode signing and capabilities

#### Issue 3: Push Notifications Not Working
**Symptoms:** Local notifications work but remote don't
**Solutions:**
1. Check Supabase function deployment
2. Verify database table exists
3. Check edge function logs
4. Ensure APNs configuration (for production)

#### Issue 4: Badge Count Issues
**Symptoms:** Badge count not updating correctly
**Solutions:**
1. Check `NotificationService` integration
2. Verify badge clearing on app open
3. Check notification read status in database

### Debug Commands

#### Check Device Token Registration
```sql
-- Check if device tokens are stored
SELECT * FROM user_device_tokens 
WHERE user_id = 'your-user-id'::UUID;
```

#### Check Recent Notifications
```sql
-- Check recent notifications
SELECT * FROM notifications 
WHERE user_id = 'your-user-id'::UUID 
ORDER BY created_at DESC 
LIMIT 10;
```

#### Test Edge Function Directly
```bash
# Test the edge function
curl -X POST 'https://your-project.supabase.co/functions/v1/send-push-notification' \
  -H 'Authorization: Bearer your-anon-key' \
  -H 'Content-Type: application/json' \
  -d '{
    "userId": "your-user-id",
    "title": "Test",
    "body": "Test notification",
    "type": "test",
    "data": {},
    "badge": 1
  }'
```

## 📊 Expected Results

### Successful Test Results

#### Console Logs
```
✅ [AppDelegate] Device Token received: 1234567890abcdef...
✅ Device token successfully sent to backend: 1234567890abcdef...
✅ Push notification sent: ["successful": 1, "failed": 0]
```

#### Database Results
```sql
-- Should show your device token
SELECT * FROM user_device_tokens WHERE user_id = 'your-user-id';

-- Should show test notifications
SELECT * FROM notifications WHERE user_id = 'your-user-id' ORDER BY created_at DESC;
```

#### App Behavior
- ✅ Local notifications appear immediately
- ✅ Remote notifications arrive within seconds
- ✅ Badge count updates correctly
- ✅ Notification actions work (if implemented)
- ✅ Deep linking works (if implemented)

## 🎉 Success Criteria

Your push notification system is working correctly when:

1. ✅ **Local notifications** appear when app is in background
2. ✅ **Device tokens** are logged and stored in database
3. ✅ **Remote notifications** arrive from Supabase edge function
4. ✅ **Badge counts** update correctly
5. ✅ **Notification actions** work (like, reply, follow)
6. ✅ **Deep linking** navigates to correct content
7. ✅ **User preferences** are respected

## 📱 Next Steps

After successful testing:

1. **Remove test code** from production builds
2. **Set up APNs for production** deployment
3. **Implement notification analytics** to track engagement
4. **Add rich notifications** with images and custom UI
5. **Set up notification scheduling** for weekly recaps
6. **Implement A/B testing** for notification strategies

## 🆘 Getting Help

If you encounter issues:

1. **Check this troubleshooting guide**
2. **Review console logs** for error messages
3. **Verify all configuration steps** are completed
4. **Test with local notifications first**
5. **Check Supabase function logs** for backend errors
6. **Consult Apple's push notification documentation**

---

**Happy Testing! 🚀** 