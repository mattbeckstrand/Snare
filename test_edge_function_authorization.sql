-- Test Different Authorization Methods
-- This will help us figure out what the edge function expects

-- Test 1: With Authorization Bearer header
SELECT 
    'Test 1: Authorization Bearer' as test_type,
    status,
    content::text as response
FROM http((
    'POST',
    'https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification',
    ARRAY[
        http_header('Content-Type', 'application/json'),
        http_header('Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3MzQ5NzE5NzAsImV4cCI6MjA1MDU0Nzk3MH0.Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8')
    ],
    'application/json',
    '{"userId":"YOUR_USER_ID","title":"Auth Test 1","body":"Testing Authorization Bearer","type":"test","badge":1}'
));

-- Test 2: With both apikey and Authorization headers
SELECT 
    'Test 2: Both Headers' as test_type,
    status,
    content::text as response
FROM http((
    'POST',
    'https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification',
    ARRAY[
        http_header('Content-Type', 'application/json'),
        http_header('apikey', 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3MzQ5NzE5NzAsImV4cCI6MjA1MDU0Nzk3MH0.Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8'),
        http_header('Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3MzQ5NzE5NzAsImV4cCI6MjA1MDU0Nzk3MH0.Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8Ej8')
    ],
    'application/json',
    '{"userId":"YOUR_USER_ID","title":"Auth Test 2","body":"Testing both headers","type":"test","badge":1}'
));

-- Test 3: No authorization (to see if it's required)
SELECT 
    'Test 3: No Auth' as test_type,
    status,
    content::text as response
FROM http((
    'POST',
    'https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification',
    ARRAY[
        http_header('Content-Type', 'application/json')
    ],
    'application/json',
    '{"userId":"YOUR_USER_ID","title":"Auth Test 3","body":"Testing no auth","type":"test","badge":1}'
)); 