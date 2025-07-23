# 🚨 Critical Push Notification Fixes

Based on your edge function logs, here are the critical issues and their solutions:

## 🔍 Issues Identified

### 1. **No Device Tokens Found** (Primary Issue)
- **Problem**: Edge function reports `Found device tokens: 0` for user `97fd881a-4651-4793-a8d3-04d520406143`
- **Cause**: Device tokens are not being properly registered in the database
- **Impact**: Push notifications cannot be sent because there are no recipients

### 2. **Invalid Provider Token Error**
- **Problem**: APNs returns `403 {"reason":"InvalidProviderToken"}`
- **Cause**: JWT tokens are not properly signed for APNs authentication
- **Impact**: Even when device tokens exist, notifications fail to send

### 3. **Placeholder JWT Usage**
- **Problem**: Edge function logs show `Using placeholder JWT (not properly signed)`
- **Cause**: JWT creation function was using placeholder tokens instead of proper signing
- **Impact**: APNs authentication fails

## 🛠️ Fixes Applied

### ✅ Fixed Edge Function JWT Creation

The edge function has been updated with proper JWT signing:

```typescript
// Before: Placeholder JWT
return 'placeholder-jwt-token'

// After: Proper JWT signing with ECDSA
const cryptoKey = await crypto.subtle.importKey(
  'pkcs8',
  keyData,
  {
    name: 'ECDSA',
    namedCurve: 'P-256'
  },
  false,
  ['sign']
)

const jwt = await create(header, payload, cryptoKey)
```

### ✅ Added djwt Library Import

```typescript
import { create, verify } from "https://deno.land/x/djwt@v2.8/mod.ts"
```

## 🔧 Next Steps to Complete the Fix

### Step 1: Deploy the Updated Edge Function

```bash
# Deploy the updated edge function
supabase functions deploy send-push-notification
```

### Step 2: Run Device Token Debug Script

Run the `debug_device_tokens.sql` script in your Supabase SQL editor to diagnose device token issues:

```sql
-- This will check:
-- 1. If user_device_tokens table exists
-- 2. If the specific user has tokens
-- 3. Recent token registrations
-- 4. RLS policies
-- 5. Function availability
```

### Step 3: Verify APNs Configuration

Ensure these environment variables are set in your Supabase project:

```bash
# Required APNs environment variables
APNS_KEY_ID=your_key_id
APNS_TEAM_ID=your_team_id
APNS_PRIVATE_KEY=your_private_key
APNS_BUNDLE_ID=your_bundle_id
```

### Step 4: Test Device Token Registration

1. **On iOS Device**: 
   - Open the app
   - Go to Settings → Notifications
   - Ensure notifications are enabled
   - Check app logs for device token registration

2. **Check AppDelegate Logs**:
   Look for these log messages:
   ```
   ✅ [AppDelegate] Device Token received: [token]
   ✅ Device token successfully sent to backend: [token]
   ```

### Step 5: Test Push Notifications

Use the comprehensive test script:

```sql
-- Replace YOUR_USER_ID with the actual user ID
SELECT send_push_notification(
    'YOUR_USER_ID'::UUID,
    '🧪 Test Notification',
    'This is a test notification after fixes',
    'test',
    '{"test": true}'::jsonb,
    1
);
```

## 🔍 Debugging Commands

### Check Edge Function Logs
```bash
supabase functions logs send-push-notification --follow
```

### Check Device Token Registration
```sql
-- Check if tokens exist for the user from logs
SELECT * FROM user_device_tokens 
WHERE user_id = '97fd881a-4651-4793-a8d3-04d520406143'::UUID;
```

### Test APNs Configuration
```sql
-- Test if APNs environment variables are accessible
SELECT 
    CASE 
        WHEN current_setting('app.apns_key_id', true) IS NOT NULL THEN '✅ APNS_KEY_ID set'
        ELSE '❌ APNS_KEY_ID not set'
    END as key_id_status,
    CASE 
        WHEN current_setting('app.apns_team_id', true) IS NOT NULL THEN '✅ APNS_TEAM_ID set'
        ELSE '❌ APNS_TEAM_ID not set'
    END as team_id_status;
```

## 🚨 Critical Checks

### 1. Device Token Registration
- [ ] iOS app is requesting notification permissions
- [ ] Device token is being received in AppDelegate
- [ ] Token is being sent to Supabase successfully
- [ ] Token appears in `user_device_tokens` table

### 2. APNs Configuration
- [ ] APNs environment variables are set
- [ ] JWT tokens are properly signed
- [ ] Bundle ID matches your app
- [ ] Team ID and Key ID are correct

### 3. Edge Function
- [ ] Function is deployed with latest code
- [ ] Function can access environment variables
- [ ] Function can query the database
- [ ] Function can create proper JWTs

## 📱 iOS App Verification

Check these in your iOS app:

1. **Notification Permissions**:
   ```swift
   UNUserNotificationCenter.current().getNotificationSettings { settings in
       print("Authorization status: \(settings.authorizationStatus.rawValue)")
   }
   ```

2. **Device Token Registration**:
   ```swift
   // Should be called automatically
   func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data)
   ```

3. **Token Storage**:
   ```swift
   // Check if token is being sent to Supabase
   try await SupabaseService.shared.client
       .from("user_device_tokens")
       .upsert(deviceTokenData)
       .execute()
   ```

## 🎯 Expected Results After Fix

1. **Device Tokens**: Should find tokens for users
2. **JWT Creation**: Should create properly signed JWTs
3. **APNs Requests**: Should succeed with 200 status
4. **Push Notifications**: Should be delivered to devices

## 📞 If Issues Persist

1. **Check Supabase Dashboard**: Verify environment variables
2. **Check iOS Console**: Look for device token registration logs
3. **Check Edge Function Logs**: Monitor for JWT creation errors
4. **Test with Development APNs**: Use sandbox environment for testing

---

**Priority**: Fix device token registration first, then APNs configuration, then test end-to-end. 