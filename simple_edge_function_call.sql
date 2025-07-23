-- Simple Edge Function Call
-- This bypasses the database function and calls the edge function directly

-- Test calling the edge function directly with a simple approach
SELECT 
    'Direct Edge Function Test' as test_type,
    status,
    content::text as response
FROM http((
    'POST',
    'https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification',
    ARRAY[
        http_header('Content-Type', 'application/json'),
        http_header('apikey', 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3MzQ5NzE5NzAsImV4cCI6MjA1MDU0Nzk3MH0.Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8')
    ],
    'application/json',
    '{"userId":"YOUR_USER_ID","title":"Direct Test","body":"Testing direct edge function call","type":"test","badge":1}'
)); 