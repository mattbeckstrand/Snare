# Push Notification Setup for Individual Apple Developer Accounts

## Problem
Both developers have **Individual** Apple Developer accounts, which means:
- Cannot add each other to teams
- Cannot share Team IDs
- Need to use the same credentials for the same bundle ID

## Solution: Use the bundle owner's credentials

### For the bundle owner (you - jackqcook):

1. **Export your provisioning profile:**
   - Open Xcode
   - Go to Xcode → Preferences → Accounts
   - Select your Apple ID
   - Click "Manage Certificates..."
   - Export your development certificate and provisioning profile

2. **Share these files with your friend:**
   - Your development certificate (.p12 file)
   - Your provisioning profile (.mobileprovision file)
   - The password for the .p12 file

### For your friend:

1. **Create LocalConfig.xcconfig:**
   ```xcconfig
   // LocalConfig.xcconfig
   // Using jackqcook's credentials for shared development
   
   // Use jackqcook's team ID (owns the bundle)
   DEVELOPMENT_TEAM = ACT2996D3M
   
   // Use jackqcook's bundle ID (has APNs configured)
   PRODUCT_BUNDLE_IDENTIFIER = com.jackqcook.snare
   ```

2. **Import the provisioning profile:**
   - Open Xcode
   - Go to Xcode → Preferences → Accounts
   - Select your Apple ID
   - Click "Manage Certificates..."
   - Import the .p12 certificate file
   - Import the .mobileprovision file

3. **Test on a physical device:**
   - Build and run on a physical device (not simulator)
   - Check that device tokens are being generated and stored

## Alternative Solutions

### Option 1: Create a development bundle ID
Create `com.jackqcook.snare.dev` for development and configure separate APNs keys.

### Option 2: Your friend uses their own bundle ID
Your friend uses their own bundle ID and you configure separate APNs keys for it.

### Option 3: Upgrade to Apple Developer Program
One of you could upgrade to the Apple Developer Program ($99/year) to create a team.

## Verification Steps

1. **Check device token generation:**
   ```bash
   ./check_database_tokens.sql
   ```

2. **Test push notifications:**
   ```bash
   ./test_push_function.sh
   ```

3. **Check app logs for:**
   ```
   ✅ [AppDelegate] Device Token received and stored: [token]
   ✅ [PushNotificationService] Device token successfully sent to backend: [token]
   ```

## Important Notes

- **Never commit LocalConfig.xcconfig** to git (it should be in .gitignore)
- **Test only on physical devices** (not simulator)
- **Make sure notification permissions are granted**
- **Verify user is logged in** when device token is received 