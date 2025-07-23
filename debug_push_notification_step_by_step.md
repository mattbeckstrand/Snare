# Push Notification Debugging Guide

Let's systematically debug why push notifications aren't working despite the logs showing success.

## 🔍 **Step 1: Check if Edge Function is Actually Being Called**

### **From iOS App:**
1. **Tap "Test Edge Function"** button in Settings → Notifications
2. **Check Xcode Console** for these specific logs:
   ```
   🔔 [PushNotificationService] Testing edge function directly...
   🔔 [PushNotificationService] Edge function response: 200
   ✅ [PushNotificationService] Push notification sent successfully
   ```

### **If you DON'T see these logs:**
- The button isn't working or the function isn't being called
- Check if you're logged in to your account
- Check if there are any Swift compilation errors

## 🔍 **Step 2: Check Supabase Edge Function Logs**

### **Go to Supabase Dashboard:**
1. **Edge Functions** → **send-push-notification**
2. **Click "Logs"** tab
3. **Look for recent activity** after tapping the test button

### **What to Look For:**
- `[Edge Function] Request received: POST`
- `[Edge Function] Found device tokens: 1`
- `[Edge Function] APNs error: 400 {"reason":"BadDeviceToken"}`

## 🔍 **Step 3: Check Device Token Status**

### **Run this SQL in Supabase:**
```sql
-- Check if your device token is in the database
SELECT * FROM user_device_tokens 
WHERE user_id = '8E3C4A5A-51AD-4292-BDAA-4EF6820E6948'::UUID;
```

### **Expected Result:**
- Should show your device token: `ba9c9cb7be5ba59c8cf5459191e081afca9b02ce5dd86b8aedbca5d0ec11cfe8`

## 🔍 **Step 4: Check APNs Configuration**

### **The logs show APNs is configured, but let's verify:**
1. **Go to Supabase Dashboard** → **Settings** → **Edge Functions**
2. **Check if these secrets are set:**
   - `SUPABASE_APNS_KEY_ID`
   - `SUPABASE_APNS_TEAM_ID`
   - `SUPABASE_APNS_PRIVATE_KEY`
   - `SUPABASE_APNS_BUNDLE_ID`

## 🔍 **Step 5: Test Manual Edge Function Invocation**

### **From Supabase Dashboard:**
1. **Edge Functions** → **send-push-notification**
2. **Click "Invoke"**
3. **Use this payload:**
```json
{
  "userId": "8E3C4A5A-51AD-4292-BDAA-4EF6820E6948",
  "title": "Manual Test",
  "body": "Testing from Supabase Dashboard",
  "type": "test",
  "badge": 1
}
```

## 🔍 **Step 6: Check iOS Notification Settings**

### **On Your Device:**
1. **Settings** → **Notifications** → **Snare**
2. **Make sure these are ON:**
   - Allow Notifications
   - Sounds
   - Badges
   - Banners

## 🔍 **Step 7: Check App Notification Settings**

### **In Your App:**
1. **Settings** → **Notifications**
2. **Make sure "Push Notifications" is ON**
3. **Check that all notification types are enabled**

## 🚨 **Most Likely Issues**

### **1. Bad Device Token**
- The logs show "BadDeviceToken" error
- This means your device token is invalid
- **Solution**: Re-register device token

### **2. APNs Environment Mismatch**
- Development vs Production APNs
- **Solution**: Check if you're using the right APNs environment

### **3. Bundle ID Mismatch**
- APNs bundle ID doesn't match your app
- **Solution**: Verify bundle ID in APNs configuration

### **4. iOS App Not in Foreground**
- Push notifications might not show when app is active
- **Solution**: Put app in background or lock screen

## 🎯 **Next Steps**

1. **Try the "Test Edge Function" button** and share the Xcode console output
2. **Check Supabase edge function logs** after tapping the button
3. **Run the SQL query** to check device token status
4. **Try manual edge function invocation** from Supabase dashboard

Let me know what you find at each step! 