-- Test Basic Edge Function Access
-- This will help us understand if the issue is with this specific function or all edge functions

-- Test 1: Try to call a simple edge function (if you have one)
-- Replace with any other edge function you have
SELECT 
    'Basic Edge Function Test' as test_type,
    status,
    content::text as response
FROM http((
    'GET',
    'https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/create-report',
    ARRAY[
        http_header('Content-Type', 'application/json'),
        http_header('apikey', 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3MzQ5NzE5NzAsImV4cCI6MjA1MDU0Nzk3MH0.Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8')
    ],
    'application/json',
    '{}'
));

-- Test 2: Check if we can access the edge function URL at all
SELECT 
    'URL Access Test' as test_type,
    status,
    content::text as response
FROM http((
    'GET',
    'https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification',
    ARRAY[
        http_header('Content-Type', 'application/json')
    ],
    '',
    ''
)); 