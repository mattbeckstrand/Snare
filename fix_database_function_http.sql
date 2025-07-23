-- Fix Database Function to Actually Call Edge Function
-- This will make the database function call the edge function via HTTP

-- Drop the existing function
DROP FUNCTION IF EXISTS send_push_notification(UUID, TEXT, TEXT, TEXT, JSONB, INTEGER);

-- Create the corrected function that actually calls the edge function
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
    total_success INTEGER := 0;
    total_failed INTEGER := 0;
    http_response RECORD;
BEGIN
    -- Get device tokens for the user
    SELECT array_agg(device_token) INTO device_tokens
    FROM get_user_device_tokens(user_uuid);
    
    -- If no device tokens found, return empty result
    IF device_tokens IS NULL OR array_length(device_tokens, 1) IS NULL THEN
        RETURN jsonb_build_object(
            'success', false,
            'message', 'No device tokens found for user',
            'sent', 0,
            'failed', 0
        );
    END IF;
    
    -- Set the edge function URL
    edge_function_url := 'https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification';
    
    -- Call the edge function for each device token
    FOREACH token IN ARRAY device_tokens
    LOOP
        BEGIN
            -- Make HTTP request to edge function
            SELECT * INTO http_response
            FROM http((
                'POST',
                edge_function_url,
                ARRAY[
                    http_header('Content-Type', 'application/json'),
                    http_header('Authorization', 'Bearer ' || current_setting('request.jwt.claim', true))
                ],
                'application/json',
                jsonb_build_object(
                    'userId', user_uuid::TEXT,
                    'title', title,
                    'body', body,
                    'type', notification_type,
                    'data', data,
                    'badge', badge_count
                )::TEXT
            ));
            
            -- Parse the response
            response := http_response.content::jsonb;
            
            -- Check if the request was successful
            IF http_response.status = 200 AND response->>'success' = 'true' THEN
                total_success := total_success + 1;
            ELSE
                total_failed := total_failed + 1;
            END IF;
            
        EXCEPTION WHEN OTHERS THEN
            total_failed := total_failed + 1;
        END;
    END LOOP;
    
    -- Return summary
    RETURN jsonb_build_object(
        'success', total_success > 0,
        'message', 'Push notifications processed via edge function',
        'sent', total_success,
        'failed', total_failed,
        'total_tokens', array_length(device_tokens, 1)
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant necessary permissions
GRANT EXECUTE ON FUNCTION send_push_notification(UUID, TEXT, TEXT, TEXT, JSONB, INTEGER) TO authenticated; 