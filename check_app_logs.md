# 🔍 Check Your App Logs

## **Step 1: Check Xcode Console Logs**

When you run your app in Xcode, look for these specific log messages:

### **Device Token Registration**
```
✅ [AppDelegate] Device Token received: [64-character hex string]
✅ Device token successfully sent to backend: [64-character hex string]
```

### **Push Notification Service**
```
🔔 [PushNotificationService] Authorization result: true
🔔 [PushNotificationService] App registered for remote notifications: true
```

### **If you see errors like:**
```
❌ [AppDelegate] Failed to register for remote notifications: [error]
❌ Failed to send device token to backend: [error]
```

## **Step 2: Check iOS Settings**

1. **Open iOS Settings**
2. **Go to Notifications → Snare**
3. **Make sure these are enabled:**
   - ✅ Allow Notifications
   - ✅ Sounds
   - ✅ Badges
   - ✅ Lock Screen
   - ✅ Notification Center

## **Step 3: Check App State**

Make sure your app:
- ✅ Is installed and running
- ✅ Has been granted notification permissions
- ✅ Is registered for remote notifications
- ✅ Has a valid device token

## **Step 4: Test Local Notifications**

In your app, try sending a local test notification:
1. Go to Settings → Notifications
2. Tap "Send Test Notification"
3. See if local notifications work

## **Step 5: Check Supabase Edge Function Logs**

1. Go to Supabase Dashboard
2. Navigate to Edge Functions
3. Click on `send-push-notification`
4. Click on "Logs"
5. Look for recent calls and any error messages

## **Common Issues:**

### **No Device Token**
- App not registered for remote notifications
- Entitlements not configured properly
- Signing/capabilities issues

### **Device Token Not Saved**
- Network issues
- Authentication problems
- Database permission issues

### **Push Notifications Not Delivering**
- APNs not configured (development mode)
- Invalid device tokens
- Edge function errors
- iOS notification settings disabled 