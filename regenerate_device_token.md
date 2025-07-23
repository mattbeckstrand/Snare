# 🔄 Regenerate Device Token

## **The Problem**
Your device token is invalid (BadDeviceToken error). We need to generate a fresh one.

## **Step 1: Clear Old Device Token**

Run this SQL to remove the old invalid token:

```sql
-- Remove the old invalid device token
DELETE FROM user_device_tokens 
WHERE user_id = '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID
AND device_token = '1f421977c823af98b71665da843244c96e541d04e0d98e914a5d25a57e63d26b';
```

## **Step 2: Force App to Re-register**

1. **Close your Snare app completely**
2. **Delete the app from your device** (this will clear all cached data)
3. **Reinstall the app from the App Store/TestFlight**
4. **Open the app and log in**
5. **Grant notification permissions when prompted**

## **Step 3: Check New Token Registration**

After reinstalling, check your app logs for:
```
✅ [AppDelegate] Device Token received: [NEW_TOKEN]
✅ Device token successfully sent to backend: [NEW_TOKEN]
```

## **Step 4: Test with New Token**

Once you see the new token in the logs, test again:
1. Go back to the edge function test interface
2. Use the same JSON payload
3. Click "Send Request"
4. Check for the push notification

## **Alternative: Quick Fix**

If you don't want to reinstall, try:
1. **Go to iOS Settings → Notifications → Snare**
2. **Turn off notifications, then turn them back on**
3. **Restart your app**
4. **Check if a new token is generated** 