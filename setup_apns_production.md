# 🚀 Setup APNs for Production Push Notifications

## **Current Status: Development Mode**

Your edge function is currently in development mode, which means:
- ✅ Push notifications work in development
- ❌ Push notifications don't work in production
- ❌ No real device delivery

## **Step 1: Generate APNs Key**

1. **Go to Apple Developer Portal**
   - Visit https://developer.apple.com/account/
   - Sign in with your Apple Developer account

2. **Navigate to Certificates, Identifiers & Profiles**
   - Click on "Certificates, Identifiers & Profiles"

3. **Create APNs Key**
   - Click "Keys" in the left sidebar
   - Click "+" to create a new key
   - Give it a name like "Snare Push Notifications"
   - Check "Apple Push Notifications service (APNs)"
   - Click "Continue" and "Register"

4. **Download the Key**
   - Click "Download" to get the `.p8` file
   - **IMPORTANT**: Save this file securely - you can only download it once!

## **Step 2: Get Required Information**

You'll need these values:
- **Key ID**: Found in the key details (e.g., "ABC123DEF4")
- **Team ID**: Found in your developer account (e.g., "TEAM123456")
- **Bundle ID**: Your app's bundle identifier (e.g., "com.yourname.snare")

## **Step 3: Configure Supabase Environment Variables**

1. **Go to Supabase Dashboard**
   - Navigate to your project
   - Go to "Settings" → "Edge Functions"

2. **Add Environment Variables**
   - Click "Environment Variables"
   - Add these variables:

   ```
   APNS_KEY_ID=your_key_id_here
   APNS_TEAM_ID=your_team_id_here
   APNS_BUNDLE_ID=your_bundle_id_here
   APNS_PRIVATE_KEY=your_private_key_content_here
   APNS_URL=https://api.push.apple.com
   ```

3. **For APNS_PRIVATE_KEY**
   - Open the downloaded `.p8` file in a text editor
   - Copy the entire content (including the BEGIN and END lines)
   - Paste it as the value for APNS_PRIVATE_KEY

## **Step 4: Update Entitlements for Production**

When you're ready for production, update your entitlements:

```xml
<key>aps-environment</key>
<string>production</string>
```

## **Step 5: Redeploy Edge Function**

1. **In Supabase Dashboard**
   - Go to "Edge Functions"
   - Find `send-push-notification`
   - Click "Redeploy"

## **Step 6: Test Production Push Notifications**

After setup, test with:
```sql
SELECT send_push_notification(
    'your-user-id'::UUID,
    '🚀 Production Test',
    'Testing production push notifications!',
    'follow',
    jsonb_build_object('test', true, 'production', true),
    1
);
```

## **Development vs Production**

- **Development**: Uses development APNs (sandbox)
- **Production**: Uses production APNs (live)
- **TestFlight**: Uses production APNs
- **App Store**: Uses production APNs 