-- Fix Database to Edge Function Connection
-- This will make the database function actually call the edge function

-- Step 1: Create a function that actually calls the edge function
CREATE OR REPLACE FUNCTION send_push_notification(
    user_uuid UUID,
    title TEXT,
    body TEXT,
    notification_type TEXT DEFAULT 'default',
    data JSONB DEFAULT '{}'::jsonb,
    badge_count INTEGER DEFAULT 1
)
RETURNS JSONB AS $$
DECLARE
    device_tokens TEXT[];
    token TEXT;
    edge_function_url TEXT;
    response JSONB;
    success_count INTEGER := 0;
    failed_count INTEGER := 0;
BEGIN
    -- Get device tokens for the user
    SELECT array_agg(device_token) INTO device_tokens
    FROM user_device_tokens 
    WHERE user_id = user_uuid;
    
    -- If no device tokens found, return empty result
    IF device_tokens IS NULL OR array_length(device_tokens, 1) IS NULL THEN
        RETURN jsonb_build_object(
            'success', false,
            'message', 'No device tokens found for user',
            'sent', 0,
            'failed', 0
        );
    END IF;
    
    -- Get the edge function URL from environment
    edge_function_url := current_setting('app.settings.supabase_url') || '/functions/v1/send-push-notification';
    
    -- Send push notification to each device token via edge function
    FOREACH token IN ARRAY device_tokens
    LOOP
        BEGIN
            -- Call the edge function via HTTP
            SELECT content::jsonb INTO response
            FROM http((
                'POST',
                edge_function_url,
                ARRAY[
                    ('Authorization', 'Bearer ' || current_setting('app.settings.supabase_anon_key')),
                    ('Content-Type', 'application/json')
                ],
                'application/json',
                jsonb_build_object(
                    'userId', user_uuid::text,
                    'title', title,
                    'body', body,
                    'type', notification_type,
                    'data', data,
                    'badge', badge_count
                )::text
            ));
            
            IF response->>'success' = 'true' THEN
                success_count := success_count + 1;
            ELSE
                failed_count := failed_count + 1;
            END IF;
            
        EXCEPTION WHEN OTHERS THEN
            failed_count := failed_count + 1;
        END;
    END LOOP;
    
    -- Return the result
    RETURN jsonb_build_object(
        'success', success_count > 0,
        'message', 'Push notifications processed',
        'sent', success_count,
        'failed', failed_count,
        'total_tokens', array_length(device_tokens, 1)
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Step 2: Grant permissions
GRANT EXECUTE ON FUNCTION send_push_notification(UUID, TEXT, TEXT, TEXT, JSONB, INTEGER) TO authenticated;

-- Step 3: Test the connection
SELECT 
    'Testing Database to Edge Function Connection' as test_name,
    send_push_notification(
        '8e3c4a5a-51ad-4292-bdaa-4ef6820e6948'::UUID,
        '🔗 Connection Test',
        'Testing if database function now calls edge function',
        'follow',
        jsonb_build_object('connection_test', true, 'timestamp', NOW()::TEXT),
        1
    ) as result; 