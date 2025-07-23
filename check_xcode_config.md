# 🔧 Check Xcode Configuration

## **Step 1: Verify Entitlements File**

1. **Open your Xcode project**
2. **Select your target (Snare)**
3. **Go to "Signing & Capabilities" tab**
4. **Check if "Push Notifications" capability is added**
5. **Verify the entitlements file is selected**

## **Step 2: Check Bundle Identifier**

1. **In Xcode, select your target**
2. **Go to "General" tab**
3. **Check "Bundle Identifier"**
4. **Make sure it matches what's configured in your Supabase/APNs setup**

## **Step 3: Check Signing**

1. **In "Signing & Capabilities"**
2. **Make sure "Automatically manage signing" is checked**
3. **Select your Team**
4. **Verify the Provisioning Profile includes push notifications**

## **Step 4: Check Capabilities**

1. **In "Signing & Capabilities"**
2. **Click "+ Capability"**
3. **Add "Push Notifications" if not already added**
4. **This should automatically add the entitlements**

## **Step 5: Clean and Rebuild**

1. **In Xcode menu: Product → Clean Build Folder**
2. **Product → Build**
3. **Run the app again**

## **Step 6: Check Console Logs**

When you run the app, look for:
```
🔔 [AppDelegate] Application did finish launching
🔔 [AppDelegate] Push notification delegate set
🔔 [AppDelegate] App registered for remote notifications: true/false
✅ [AppDelegate] Device Token received: [token]
✅ Device token successfully sent to backend: [token]
```

## **Common Issues:**

### **No Device Token Received**
- Push Notifications capability not added
- Entitlements file not configured
- Signing issues
- Bundle identifier mismatch

### **Device Token Not Saved to Database**
- Network connectivity issues
- Authentication problems
- Database permissions
- User not logged in 