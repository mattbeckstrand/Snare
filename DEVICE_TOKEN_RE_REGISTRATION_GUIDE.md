# Device Token Re-registration Guide

## 🚨 **What Happened**

The cleanup script removed ALL device tokens (including valid ones) for the user `97fd881a-4651-4793-a8d3-04d520406143`. This is why the edge function is finding 0 device tokens.

## 🔧 **Solution: Re-register Device Tokens**

### **Step 1: Check Current State**
Run this in your Supabase SQL Editor:
```sql
-- Copy and run check_and_fix_device_tokens.sql
```

### **Step 2: Re-register Device Tokens**

The user needs to open the iOS app and trigger device token registration:

#### **Option A: Automatic Registration**
1. **Open the iOS app** on the user's device
2. **Log in** to the app
3. **Grant notification permissions** when prompted
4. **Check console logs** for device token registration

#### **Option B: Force Re-registration**
Add this to your iOS app temporarily:

```swift
// Add this to any view or action
Button("Re-register Device Token") {
    Task {
        // Force re-registration
        await PushNotificationService.shared.requestAuthorization()
    }
}
```

### **Step 3: Verify Registration**

After the user opens the app, check for these console logs:
```
✅ [AppDelegate] Device Token received: [64-character hex string]
✅ Device token successfully sent to backend: [64-character hex string]
```

### **Step 4: Test Push Notifications**

Once device tokens are registered, test with:
```sql
SELECT send_push_notification(
    '97fd881a-4651-4793-a8d3-04d520406143'::UUID,
    '🎉 Device Token Re-registered',
    'Your device token has been successfully re-registered!',
    'test',
    jsonb_build_object('test', 're_registration'),
    1
);
```

## 🔍 **Why This Happened**

1. **Invalid Test Tokens**: The user had test device tokens like "test-device-token-17"
2. **Cleanup Script**: Removed ALL tokens for the user (including any valid ones)
3. **No Valid Tokens**: User now has 0 device tokens registered

## 🛠️ **Prevention for Future**

### **Better Cleanup Script**
Update the cleanup script to be more selective:

```sql
-- Only remove tokens that are clearly invalid
DELETE FROM user_device_tokens 
WHERE device_token LIKE 'test-device-token-%'  -- Only test tokens
   OR (LENGTH(device_token) < 64 AND device_token NOT LIKE 'test-device-token-%')  -- Too short but not test tokens
   OR (device_token ~ '[^a-fA-F0-9]' AND device_token NOT LIKE 'test-device-token-%');  -- Non-hex but not test tokens
```

### **Token Validation**
Add validation before storing tokens:

```swift
// In AppDelegate.swift, validate token before saving
func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let tokenString = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
    
    // Validate token format
    guard tokenString.count == 64 && tokenString.range(of: "^[a-fA-F0-9]+$", options: .regularExpression) != nil else {
        print("❌ [AppDelegate] Invalid device token format: \(tokenString)")
        return
    }
    
    print("✅ [AppDelegate] Device Token received: \(tokenString)")
    // ... rest of the code
}
```

## 🎯 **Expected Results**

After re-registration:
- ✅ **Device Token**: 64-character hex string
- ✅ **Database**: Token stored in `user_device_tokens` table
- ✅ **Push Notifications**: Should work for the user
- ✅ **Edge Function Logs**: Should show "Found device tokens: 1"

The key is getting the user to open the app and re-register their device token! 📱 