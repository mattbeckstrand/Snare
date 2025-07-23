# Push Notification Troubleshooting Guide

## 🚨 **Current Issues Identified**

Based on the codebase analysis, here are the most likely issues preventing push notifications from working:

### 1. **Database Setup Issues**
- The `user_device_tokens` table might not be properly created
- Device tokens might not be getting stored correctly
- RLS policies might be blocking access

### 2. **Supabase Edge Function Issues**
- The edge function might not be deployed to your Supabase project
- APNs credentials might not be configured
- Function might be failing silently

### 3. **iOS App Issues**
- Device tokens might not be getting registered
- Notification permissions might not be properly granted
- App might not be properly configured for push notifications

## 🔧 **Step-by-Step Fix**

### **Step 1: Database Setup**

1. **Run the database setup script**:
   ```sql
   -- Copy and paste the contents of database_setup_push_notifications_safe.sql
   -- into your Supabase SQL editor and run it
   ```

2. **Run the debug script**:
   ```sql
   -- Copy and paste the contents of debug_push_notifications.sql
   -- into your Supabase SQL editor and run it
   ```

3. **Check the results**:
   - Look for any error messages
   - Verify that the `user_device_tokens` table exists
   - Check if you have any device tokens stored

### **Step 2: Deploy Supabase Edge Function**

1. **Start Supabase locally** (if not already running):
   ```bash
   cd supabase
   supabase start
   ```

2. **Deploy the edge function**:
   ```bash
   supabase functions deploy send-push-notification
   ```

3. **Check function status**:
   ```bash
   supabase functions list
   ```

### **Step 3: Test Device Token Registration**

1. **Build and run your app**
2. **Check console logs** for:
   ```
   ✅ [AppDelegate] Device Token received: [64-character hex string]
   ✅ Device token successfully sent to backend: [64-character hex string]
   ```

3. **If you don't see these logs**:
   - Check that notification permissions are granted
   - Verify the AppDelegate is properly connected
   - Check that the user is authenticated

### **Step 4: Test Push Notifications**

1. **Use the test view in your app**:
   - Navigate to the PushNotificationTestView
   - Run the "Test Local Notification" first
   - Then run the "Test Push Notification"

2. **Check the results**:
   - Local notifications should work immediately
   - Push notifications might take a moment

### **Step 5: APNs Configuration (Production)**

If you're testing on a real device and want production notifications:

1. **Create APNs key in Apple Developer Console**:
   - Go to Certificates, Identifiers & Profiles
   - Create a new APNs Authentication Key
   - Download the .p8 file

2. **Add to Supabase environment variables**:
   ```bash
   supabase secrets set APNS_KEY_ID=your_key_id
   supabase secrets set APNS_TEAM_ID=your_team_id
   supabase secrets set APNS_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----"
   supabase secrets set APNS_BUNDLE_ID=your.bundle.identifier
   ```

## 🧪 **Testing Checklist**

### **Local Notifications (Should Work Immediately)**
- [ ] App requests notification permissions
- [ ] User grants permissions
- [ ] "Test Local Notification" button works
- [ ] Notification appears with sound and badge

### **Device Token Registration**
- [ ] Device token is logged in console
- [ ] Token is sent to backend successfully
- [ ] Token appears in `user_device_tokens` table

### **Push Notifications**
- [ ] Edge function is deployed
- [ ] "Test Push Notification" button works
- [ ] Notification is received on device
- [ ] Badge count updates correctly

## 🔍 **Debug Commands**

### **Check Database Status**
```sql
-- Run this in Supabase SQL editor
SELECT COUNT(*) FROM user_device_tokens;
SELECT COUNT(*) FROM notifications WHERE created_at > NOW() - INTERVAL '1 hour';
```

### **Check Function Logs**
```bash
# Check edge function logs
supabase functions logs send-push-notification
```

### **Test Edge Function Directly**
```bash
# Test the function with curl
curl -X POST 'http://localhost:54321/functions/v1/send-push-notification' \
  -H 'Authorization: Bearer YOUR_ANON_KEY' \
  -H 'Content-Type: application/json' \
  -d '{
    "userId": "YOUR_USER_ID",
    "title": "Test",
    "body": "Test notification",
    "type": "test",
    "data": {},
    "badge": 1
  }'
```

## 🚨 **Common Issues & Solutions**

### **Issue: "No device tokens found"**
**Solution**: 
1. Check that device tokens are being stored in the database
2. Verify the user ID matches between app and database
3. Check RLS policies aren't blocking access

### **Issue: "Edge function not found"**
**Solution**:
1. Deploy the function: `supabase functions deploy send-push-notification`
2. Check function status: `supabase functions list`

### **Issue: "Notifications not appearing"**
**Solution**:
1. Check iOS Settings → Notifications → Snare
2. Ensure "Allow Notifications" is enabled
3. Check "Sounds" and "Badges" are enabled

### **Issue: "Device token not logging"**
**Solution**:
1. Verify app has proper entitlements
2. Check that AppDelegate is properly connected
3. Ensure user is authenticated before token registration

## 📱 **iOS-Specific Issues**

### **Simulator vs Real Device**
- Push notifications don't work in iOS Simulator
- Test on a real device for push notifications
- Local notifications work in both

### **Provisioning Profile**
- Ensure your app has the correct provisioning profile
- Check that push notifications capability is enabled
- Verify the bundle identifier matches

### **Entitlements**
- Check that `aps-environment` is set to `development` or `production`
- Verify the entitlements file is properly configured

## 🎯 **Next Steps**

1. **Run the database setup script**
2. **Deploy the edge function**
3. **Test on a real device**
4. **Check console logs for errors**
5. **Use the debug script to verify setup**

If you're still having issues after following these steps, please share:
- The output from the debug script
- Any error messages from the console
- The results of the test functions 