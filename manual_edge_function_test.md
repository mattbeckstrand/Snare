# Manual Edge Function Test

Since we're getting 401 errors from the database, let's test the edge function manually from the Supabase Dashboard.

## Step 1: Go to Supabase Dashboard
1. Open your Supabase project dashboard
2. Go to **Edge Functions** in the left sidebar
3. Find the `send-push-notification` function
4. Click on it to open the function details

## Step 2: Test the Function Manually
1. Click the **"Invoke"** button
2. Use this test payload (replace YOUR_USER_ID with your actual user ID):

```json
{
  "userId": "YOUR_USER_ID",
  "title": "Manual Test",
  "body": "Testing edge function manually",
  "type": "test",
  "badge": 1
}
```

## Step 3: Check the Response
- If it returns a 200 status, the edge function is working
- Check the **Logs** tab to see what happened
- Look for any error messages

## Step 4: Check Device Tokens
If the edge function works but no notifications are sent, check if you have device tokens:

```sql
-- Check if you have device tokens registered
SELECT * FROM user_device_tokens WHERE user_id = 'YOUR_USER_ID'::UUID;
```

## Expected Results
- ✅ **Edge Function Works**: Should return 200 status
- ✅ **Logs Show Activity**: Should see logs about fetching tokens and sending notifications
- ✅ **Push Notifications**: Should receive notifications on your device

## If Edge Function Fails
If the manual test fails, the issue is with the edge function itself, not the database function.

## If Edge Function Works
If the manual test works, we know the issue is with how the database function is calling it. 