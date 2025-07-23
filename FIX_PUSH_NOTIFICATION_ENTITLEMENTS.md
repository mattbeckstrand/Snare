# Fix Push Notification Entitlements Issue

## 🚨 **Problem Identified**

Your app is getting this error:
```
❌ no valid "aps-environment" entitlement string found for application
```

This means the push notification entitlements aren't being properly applied to your app.

## 🔧 **Step-by-Step Fix**

### **Step 1: Open Xcode Project**

1. Open `Snare.xcodeproj` in Xcode
2. Select the "Snare" project in the navigator (the blue project icon)
3. Select the "Snare" target (not the project)

### **Step 2: Check Signing & Capabilities**

1. Click on the "Signing & Capabilities" tab
2. Look for "Push Notifications" in the capabilities list
3. If it's NOT there, click the "+" button and add "Push Notifications"

### **Step 3: Verify Entitlements File**

1. In the "Signing & Capabilities" tab, look for the "Entitlements File" field
2. It should show `Snare/Snare.entitlements`
3. If it's empty or shows a different file, click the dropdown and select `Snare/Snare.entitlements`

### **Step 4: Check Build Settings**

1. Click on the "Build Settings" tab
2. Search for "entitlements"
3. Look for "Code Signing Entitlements"
4. Make sure it's set to `Snare/Snare.entitlements`

### **Step 5: Verify Provisioning Profile**

1. Go back to "Signing & Capabilities"
2. Check that you have a valid provisioning profile
3. Make sure it includes push notification capabilities

### **Step 6: Clean and Rebuild**

1. In Xcode menu: Product → Clean Build Folder
2. Build the project again

## 🧪 **Alternative Fix: Manual Entitlements Setup**

If the above doesn't work, try this manual approach:

### **Option A: Add Push Notifications Capability**

1. In Xcode, select your project
2. Select the "Snare" target
3. Go to "Signing & Capabilities"
4. Click the "+" button
5. Search for "Push Notifications"
6. Add it

This will automatically:
- Add the `aps-environment` entitlement
- Update your entitlements file
- Configure the necessary settings

### **Option B: Update Entitlements File Manually**

If you need to manually update the entitlements file, make sure it contains:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-only</key>
    <true/>
    <key>aps-environment</key>
    <string>development</string>
</dict>
</plist>
```

## 🔍 **Verification Steps**

After making the changes:

1. **Clean Build**: Product → Clean Build Folder
2. **Build Project**: Product → Build
3. **Run on Device**: Make sure to test on a real device (not simulator)
4. **Check Console**: Look for these logs:
   ```
   ✅ [AppDelegate] Device Token received: [64-character hex string]
   ✅ Device token successfully sent to backend: [64-character hex string]
   ```

## 🚨 **Common Issues**

### **Issue: "No provisioning profile found"**
**Solution**: 
1. Make sure you have a valid Apple Developer account
2. Create a provisioning profile with push notification capabilities
3. Download and install the provisioning profile in Xcode

### **Issue: "Entitlements file not found"**
**Solution**:
1. Make sure the entitlements file path is correct in build settings
2. Check that the file exists in the project
3. Add the file to your target if it's not included

### **Issue: "Invalid entitlements"**
**Solution**:
1. Check that the entitlements file is valid XML
2. Make sure the `aps-environment` key is set to `development` or `production`
3. Verify the file is properly referenced in build settings

## 📱 **Testing After Fix**

1. **Build and run the app**
2. **Grant notification permissions**
3. **Check console for device token**:
   ```
   ✅ [AppDelegate] Device Token received: [64-character hex string]
   ```
4. **Test local notifications** in the app
5. **Test push notifications** using the test view

## 🎯 **Next Steps**

Once the entitlements are fixed:

1. **Run the database setup script** (`database_setup_push_notifications_safe.sql`)
2. **Deploy the edge function** (`supabase functions deploy send-push-notification`)
3. **Test push notifications** using the test view in your app

The entitlements fix should resolve the device token registration issue, and then you can proceed with testing the full push notification system. 