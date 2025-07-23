-- Simple Database Function (Less Error-Prone)
-- This version is simplified to avoid 500 errors

-- Drop the existing function
DROP FUNCTION IF EXISTS send_push_notification(UUID, TEXT, TEXT, TEXT, JSONB, INTEGER);

-- Create a simpler version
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
    edge_function_url TEXT;
    http_response RECORD;
    request_body TEXT;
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
    
    -- Build request body as simple text
    request_body := '{"userId":"' || user_uuid::TEXT || '","title":"' || title || '","body":"' || body || '","type":"' || notification_type || '","badge":' || badge_count || '}';
    
    -- Make HTTP request to edge function
    SELECT * INTO http_response
    FROM http((
        'POST',
        edge_function_url,
        ARRAY[
            http_header('Content-Type', 'application/json')
        ],
        'application/json',
        request_body
    ));
    
    -- Return the response
    RETURN jsonb_build_object(
        'success', http_response.status = 200,
        'message', 'HTTP request completed',
        'status', http_response.status,
        'response', http_response.content::text,
        'device_tokens_count', array_length(device_tokens, 1)
    );
    
EXCEPTION WHEN OTHERS THEN
    -- Return error information
    RETURN jsonb_build_object(
        'success', false,
        'message', 'Database function error: ' || SQLERRM,
        'error_code', SQLSTATE,
        'device_tokens_count', COALESCE(array_length(device_tokens, 1), 0)
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant necessary permissions
GRANT EXECUTE ON FUNCTION send_push_notification(UUID, TEXT, TEXT, TEXT, JSONB, INTEGER) TO authenticated; 