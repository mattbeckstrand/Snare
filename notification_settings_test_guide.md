# Notification Settings Test Guide

The push notification test buttons are now available in your app's notification settings!

## 📱 **How to Access the Test Buttons**

### **Step 1: Navigate to Settings**
1. Open your Snare app
2. Go to **Settings** (usually in the profile or main menu)
3. Tap on **"Notifications"**

### **Step 2: Find the Test Buttons**
Scroll down to the **"Management"** section. You'll see these buttons:

- 🧪 **Test Local Notification** - Tests local notifications (orange)
- 🚀 **Test Push Notification** - Tests the old database function approach (green)
- 🔔 **Test Edge Function** - **NEW!** Tests direct edge function call (purple)
- 📱 **Register Device Token** - **NEW!** Forces device token registration (blue)

## 🎯 **Recommended Testing Order**

### **1. Register Device Token** 📱
- Tap this first to ensure your device token is registered
- Check Xcode console for token registration logs
- Should show: "Device token registration triggered!"

### **2. Test Edge Function** 🔔
- This is the **main test** we want to try
- Calls the edge function directly from your iOS app
- Should show: "Edge function test completed!"
- Check Xcode console for detailed logs

### **3. Check Results**
- **Xcode Console**: Look for edge function response logs
- **Supabase Dashboard**: Check edge function logs for activity
- **Your Device**: Should receive push notification

## 🔍 **What to Look For**

### **In Xcode Console:**
```
🔔 [PushNotificationService] Testing edge function directly...
🔔 [PushNotificationService] Edge function response: 200
✅ [PushNotificationService] Push notification sent successfully
```

### **In Supabase Edge Function Logs:**
```
🔔 [Edge Function] Request received: POST
🔔 [Edge Function] Creating Supabase client...
🔔 [Edge Function] Parsing request body...
🔔 [Edge Function] Fetching device tokens for user: YOUR_USER_ID
🔔 [Edge Function] Found device tokens: 2
🔔 [Edge Function] Sending push notifications to 2 devices...
```

## 🚨 **Troubleshooting**

### **If "Test Edge Function" Fails:**
1. Make sure you're logged in to your account
2. Check Xcode console for error details
3. Try "Register Device Token" first
4. Check Supabase edge function logs

### **If No Push Notification Received:**
1. Check if notifications are enabled in app settings
2. Verify device token was registered successfully
3. Check edge function logs for APNs errors
4. Make sure your device is connected to internet

## 🎉 **Expected Success**

If everything works:
- ✅ **Edge Function Called**: Direct from iOS app
- ✅ **Push Notification Sent**: To your device
- ✅ **No Database Function Needed**: Bypasses the 401 issue
- ✅ **Proper Authentication**: Uses JWT from iOS app

The "Test Edge Function" button should be the one that works! 🚀 