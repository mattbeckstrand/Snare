# Testing Edge Function with Supabase CLI

## **Option 1: Using Supabase CLI**

If you have the Supabase CLI installed:

```bash
# Test the edge function directly
supabase functions invoke send-push-notification \
  --body '{
    "userId": "8e3c4a5a-51ad-4292-bdaa-4ef6820e6948",
    "title": "🎯 CLI Test",
    "body": "Testing edge function via CLI",
    "type": "follow",
    "data": {"cli_test": true},
    "badge": 1
  }'
```

## **Option 2: Using cURL**

```bash
curl -X POST 'https://your-project-ref.supabase.co/functions/v1/send-push-notification' \
  -H 'Authorization: Bearer YOUR_ANON_KEY' \
  -H 'Content-Type: application/json' \
  -d '{
    "userId": "8e3c4a5a-51ad-4292-bdaa-4ef6820e6948",
    "title": "🎯 cURL Test",
    "body": "Testing edge function via cURL",
    "type": "follow",
    "data": {"curl_test": true},
    "badge": 1
  }'
```

## **Option 3: Check for Test Interface**

Look for:
- "Test" button in the top navigation
- "Run" button in the Code tab
- "Invoke" button in the Details tab
- Any button that says "Test Function" or similar

## **Option 4: Manual App Test**

Since the edge function logs show activity when you use the app:
1. **Open your app**
2. **Perform an action** that should trigger a notification (like, comment, follow)
3. **Check the edge function logs** immediately after
4. **Check your device** for the notification 