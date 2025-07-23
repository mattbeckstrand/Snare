# Safe Entitlements Configuration Guide

## 🚨 **What Happened**

The previous script tried to manually edit your project.pbxproj file and caused a parse error. I've restored your project from the backup, so your Xcode project should work again.

## ✅ **Your Project is Now Safe**

Your Xcode project has been restored and should open normally again.

## 🔧 **The Safe Way to Add Push Notifications**

Instead of manually editing files, let's use Xcode's built-in capabilities system, but in a very controlled way:

### **Step 1: Verify Your Project Works**
1. Open `Snare.xcodeproj` in Xcode
2. Make sure it opens without errors
3. Try building the project to ensure everything works

### **Step 2: Add Push Notifications Capability (Safely)**

**IMPORTANT**: Only do this if Step 1 works perfectly.

1. In Xcode, select the **"Snare" project** (blue icon) in the navigator
2. Select the **"Snare" target** (not the project)
3. Click the **"Signing & Capabilities"** tab
4. Look for the **"Entitlements File"** field
5. If it's empty, click the dropdown and select **`Snare/Snare.entitlements`**

**DO NOT** click the "+" button to add capabilities yet. Let's first make sure the entitlements file is properly referenced.

### **Step 3: Test the Entitlements File Reference**

1. After setting the entitlements file reference, try building the project
2. If it builds successfully, proceed to Step 4
3. If it fails, we'll use a different approach

### **Step 4: Add Push Notifications Capability (Only if Step 3 Works)**

1. In the **"Signing & Capabilities"** tab
2. Click the **"+"** button
3. Search for **"Push Notifications"**
4. Click **"Push Notifications"** to add it

### **Step 5: Alternative Approach (If Capabilities Break Things)**

If adding the capability breaks your build, we can use a different approach:

1. **Keep the entitlements file as is** (it's already correct)
2. **Manually set the build setting** in Xcode:
   - Go to **"Build Settings"** tab
   - Search for **"entitlements"**
   - Set **"Code Signing Entitlements"** to **`Snare/Snare.entitlements`**

## 🧪 **Testing**

After making any changes:

1. **Clean Build Folder**: Product → Clean Build Folder
2. **Build Project**: Product → Build
3. **Run on Device** (not simulator)
4. **Check console for device token logs**

## 🚨 **If Anything Breaks**

1. **Don't panic** - we have backups
2. **Close Xcode**
3. **Restore from backup**: `cp Snare.xcodeproj/project.pbxproj.backup Snare.xcodeproj/project.pbxproj`
4. **Try a different approach**

## 🎯 **Current Status**

- ✅ Your project is restored and should work
- ✅ Entitlements file exists and is correct
- ✅ Backup is available
- ⚠️ Need to safely configure project to use entitlements

## 📋 **Next Steps**

1. **First**: Open Xcode and verify your project works
2. **Then**: Try the safe entitlements configuration steps above
3. **Finally**: Test push notifications

Let me know if your project opens correctly now, and we can proceed with the safe configuration steps. 