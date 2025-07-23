# Manual Entitlements Setup Guide

## 🚨 **Issue Identified**

The verification script found that `CODE_SIGN_ENTITLEMENTS NOT found in project.pbxproj`, which means your entitlements file is not being used by Xcode.

## 🔧 **Manual Fix Steps**

### **Method 1: Add Push Notifications Capability (Recommended)**

1. **Open Xcode**
2. **Open `Snare.xcodeproj`**
3. **Select the "Snare" project** (blue icon) in the navigator
4. **Select the "Snare" target** (not the project)
5. **Click "Signing & Capabilities" tab**
6. **Click the "+" button** in the top left
7. **Search for "Push Notifications"**
8. **Click "Push Notifications" to add it**

This should automatically:
- Add the `aps-environment` entitlement
- Configure the entitlements file reference
- Update build settings

### **Method 2: Manual Entitlements Configuration**

If Method 1 doesn't work, follow these steps:

#### **Step 1: Verify Entitlements File**
1. In Xcode, go to **Project Navigator** (folder icon)
2. Find `Snare/Snare.entitlements`
3. Make sure it's included in your target

#### **Step 2: Set Entitlements File in Build Settings**
1. Select the **"Snare" target**
2. Go to **"Build Settings" tab**
3. Search for **"entitlements"**
4. Find **"Code Signing Entitlements"**
5. Set it to **`Snare/Snare.entitlements`**

#### **Step 3: Set Entitlements File in Signing & Capabilities**
1. Go to **"Signing & Capabilities" tab**
2. Look for **"Entitlements File" field**
3. Set it to **`Snare/Snare.entitlements`**

### **Method 3: Create New Entitlements File**

If the above methods don't work:

1. **Right-click on the "Snare" folder** in Project Navigator
2. **Select "New File..."**
3. **Choose "Entitlements File"**
4. **Name it "Snare.entitlements"**
5. **Make sure it's added to the "Snare" target**
6. **Add this content to the file:**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>aps-environment</key>
    <string>development</string>
    <key>com.apple.developer.aps-environment</key>
    <string>development</string>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-only</key>
    <true/>
</dict>
</plist>
```

## 🔍 **Verification Steps**

After making changes:

1. **Clean Build Folder**: Product → Clean Build Folder
2. **Build Project**: Product → Build
3. **Run the verification script again**:
   ```bash
   ./verify_entitlements.sh
   ```
4. **Look for**: `✅ CODE_SIGN_ENTITLEMENTS found in project.pbxproj`

## 🧪 **Testing After Fix**

1. **Build and run the app on a device** (not simulator)
2. **Grant notification permissions**
3. **Check console for**:
   ```
   ✅ [AppDelegate] Device Token received: [64-character hex string]
   ✅ Device token successfully sent to backend: [64-character hex string]
   ```

## 🚨 **Common Issues**

### **Issue: "Entitlements file not found"**
**Solution**:
1. Make sure the file path is correct
2. Check that the file is included in your target
3. Verify the file exists in the project navigator

### **Issue: "Invalid entitlements"**
**Solution**:
1. Check that the XML is valid
2. Make sure there are no extra characters
3. Verify the `aps-environment` key is set to `development`

### **Issue: "No provisioning profile"**
**Solution**:
1. Make sure you have a valid Apple Developer account
2. Create a provisioning profile with push notification capabilities
3. Download and install the provisioning profile

## 📱 **Important Notes**

- **Test on a real device** - Push notifications don't work in iOS Simulator
- **Use development provisioning profile** for testing
- **Make sure your Apple Developer account has push notification capabilities**
- **The app must be signed with a valid provisioning profile**

## 🎯 **Next Steps**

Once entitlements are fixed:

1. **Run the database setup script** (`database_setup_push_notifications_safe.sql`)
2. **Deploy the edge function** (`supabase functions deploy send-push-notification`)
3. **Test push notifications** using the test view in your app 