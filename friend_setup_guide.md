# Push Notification Setup Guide for Friend

## Prerequisites
You should have received these files from jackqcook:
- **Development certificate** (`.p12` file)
- **Provisioning profile** (`.mobileprovision` file)
- **Password** for the `.p12` file

## Step 1: Import the Certificate and Profile

### Import the Development Certificate:
1. **Open Xcode**
2. Go to **Xcode → Preferences → Accounts**
3. Select your Apple ID
4. Click **"Manage Certificates..."**
5. Click the **"+"** button in the bottom left
6. Select **"Import Certificate..."**
7. Choose the `.p12` file you received
8. Enter the password when prompted
9. Click **"Import"**

### Import the Provisioning Profile:
1. **Double-click** the `.mobileprovision` file you received
2. It should automatically install in Xcode
3. **Alternative method**: Drag the `.mobileprovision` file into Xcode

## Step 2: Create Local Configuration

### Create LocalConfig.xcconfig:
1. In your project, go to the `Configurations` folder
2. **Copy** `LocalConfig.xcconfig.template` to `LocalConfig.xcconfig`
3. **Edit** `LocalConfig.xcconfig` with these exact values:

```xcconfig
// LocalConfig.xcconfig
// Using jackqcook's credentials for shared development

// Use jackqcook's team ID (owns the bundle)
DEVELOPMENT_TEAM = ACT2996D3M

// Use jackqcook's bundle ID (has APNs configured)
PRODUCT_BUNDLE_IDENTIFIER = com.jackqcook.snare
```

**Important:** Make sure this file is in your `.gitignore` so it doesn't get committed.

## Step 3: Verify Xcode Configuration

### Check Build Settings:
1. Select your project in Xcode
2. Select the **Snare** target
3. Go to **Build Settings** tab
4. Search for "bundle identifier"
5. Verify it shows `com.jackqcook.snare`
6. Search for "development team"
7. Verify it shows `ACT2996D3M`

### Check Signing:
1. Go to **Signing & Capabilities** tab
2. Make sure **"Automatically manage signing"** is checked
3. Verify **Team** shows `ACT2996D3M`
4. Verify **Bundle Identifier** shows `com.jackqcook.snare`

## Step 4: Test on Physical Device

### Build and Run:
1. **Connect a physical device** (not simulator - push notifications don't work in simulator)
2. Select your device as the run destination
3. **Build and run** the app
4. **Grant notification permissions** when prompted

### Check for Success:
1. **Open Xcode Console** (View → Debug Area → Activate Console)
2. Look for these success messages:
   ```
   ✅ [AppDelegate] Device Token received and stored: [token]
   ✅ [PushNotificationService] Device token successfully sent to backend: [token]
   ```

## Step 5: Verify Device Token Storage

### Check Database:
Run this SQL query in your Supabase dashboard:

```sql
SELECT COUNT(*) as total_tokens FROM user_device_tokens;
```

You should see a number greater than 0.

### Test Push Notifications:
Run this command in terminal (from the project directory):

```bash
./test_push_function.sh
```

You should see a success response.

## Troubleshooting

### If you get signing errors:
1. **Clean build folder**: Product → Clean Build Folder
2. **Delete derived data**: Xcode → Preferences → Locations → Derived Data → Delete
3. **Restart Xcode**
4. **Try building again**

### If device token is not generated:
1. **Check notification permissions** in iOS Settings → Your App → Notifications
2. **Make sure you're logged in** to the app when the token is received
3. **Verify you're using a physical device** (not simulator)

### If device token is generated but not stored:
1. **Check app logs** for any error messages
2. **Verify user is authenticated** in the app
3. **Check network connectivity**

### If push notifications don't work:
1. **Verify APNs configuration** in Supabase
2. **Check device token format** in database
3. **Test with a simple notification** first

## Important Notes

- **Never commit LocalConfig.xcconfig** to git
- **Test only on physical devices** (not simulator)
- **Make sure notification permissions are granted**
- **Verify user is logged in** when device token is received
- **Use the exact Team ID and Bundle ID** provided by jackqcook

## Success Indicators

✅ App builds without signing errors  
✅ App runs on physical device  
✅ Device token is generated and stored  
✅ Push notifications are received  
✅ Database shows device tokens  

## Need Help?

If you encounter issues:
1. Check the troubleshooting section above
2. Look at Xcode console logs for error messages
3. Verify all configuration steps were followed exactly
4. Contact jackqcook with specific error messages 