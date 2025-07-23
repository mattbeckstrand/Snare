# Push Notification Final Fix Guide

## 🚨 **Critical Issue Identified**

Your push notifications are not working because **APNs environment variables are not accessible to the edge function**. The diagnostic shows:

- ✅ Edge function deployed
- ✅ Device tokens stored (6 tokens for 2 users)
- ✅ 211 notifications sent in last 24h
- ❌ **APNs not configured** (environment variables not accessible)

## 🔧 **Step-by-Step Fix**

### **Step 1: Run the Debug Test**

1. **Go to your Supabase SQL Editor**
2. **Run the debug script**: `test_edge_function_debug.sql`
3. **Check the results** and note the user ID with device tokens
4. **Run the test notification** with that user ID
5. **Check edge function logs** in Supabase Dashboard → Edge Functions → send-push-notification → Logs

### **Step 2: Fix Environment Variables**

The issue is that Supabase secrets are not automatically available to edge functions. We need to set them as environment variables:

```bash
# Set environment variables for the edge function
supabase secrets set SUPABASE_APNS_KEY_ID="your_key_id"
supabase secrets set SUPABASE_APNS_TEAM_ID="your_team_id"
supabase secrets set SUPABASE_APNS_PRIVATE_KEY="your_private_key"
supabase secrets set SUPABASE_APNS_BUNDLE_ID="your_bundle_id"
supabase secrets set SUPABASE_APNS_URL="https://api.push.apple.com"
```

### **Step 3: Redeploy Edge Function**

```bash
cd supabase
supabase functions deploy send-push-notification
```

### **Step 4: Test the Fix**

1. **Run the comprehensive diagnostic**: `comprehensive_push_diagnostic.sql`
2. **Check if APNs is now configured**
3. **Test with a real user**: `test_my_push_notifications.sql`

## 🧪 **Testing Process**

### **Phase 1: Environment Variables**
- [ ] Run debug test
- [ ] Check edge function logs
- [ ] Verify environment variables are accessible

### **Phase 2: APNs Configuration**
- [ ] Set SUPABASE_* environment variables
- [ ] Redeploy edge function
- [ ] Run diagnostic again

### **Phase 3: Real Testing**
- [ ] Test with your own user account
- [ ] Verify notifications arrive on device
- [ ] Test different notification types

## 📱 **iOS App Testing**

### **Check Device Token Registration**
1. **Build and run your app**
2. **Check console logs** for:
   ```
   ✅ [AppDelegate] Device Token received: [token]
   ✅ Device token successfully sent to backend: [token]
   ```

### **Test Local Notifications**
1. **Go to Settings → Notifications** in your app
2. **Tap "Send Test Notification"**
3. **Verify notification appears**

### **Test Remote Notifications**
1. **Use the SQL test scripts**
2. **Check if notifications arrive on device**
3. **Verify badge counts update**

## 🔍 **Debugging Commands**

### **Check Edge Function Logs**
```bash
supabase functions logs send-push-notification --follow
```

### **Check Environment Variables**
```bash
supabase secrets list | grep APNS
```

### **Test Edge Function Directly**
```sql
-- Replace with actual user ID
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,
    '🧪 Test',
    'Testing push notifications',
    'test',
    '{"test": true}'::jsonb,
    1
);
```

## 🎯 **Expected Results**

After fixing the environment variables:

1. **APNs Configuration**: ✅ Yes (instead of ❌ No)
2. **Edge Function Logs**: Show "Using APNs for production"
3. **Device Notifications**: Real push notifications arrive
4. **Badge Counts**: Update correctly
5. **Deep Linking**: Work when tapping notifications

## 🚨 **If Still Not Working**

### **Check These Common Issues:**

1. **Bundle ID Mismatch**
   - Verify bundle ID in Xcode matches APNs configuration
   - Check `Snare/Snare.entitlements` has correct `aps-environment`

2. **Provisioning Profile**
   - Ensure provisioning profile includes push notifications
   - Check Apple Developer Console for APNs key validity

3. **Device Token Issues**
   - Verify device tokens are being saved to database
   - Check if tokens are valid and not expired

4. **Network Issues**
   - Check if APNs requests are reaching Apple's servers
   - Verify firewall/proxy settings

## 📞 **Next Steps**

1. **Run the debug test** to see current environment variable status
2. **Set the SUPABASE_* environment variables**
3. **Redeploy the edge function**
4. **Test with a real device**
5. **Report back with results**

The main issue is definitely the environment variable access. Once that's fixed, your push notifications should work perfectly! 🎉 