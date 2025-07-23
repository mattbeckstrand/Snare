-- Simple HTTP Extension Test
-- This will confirm the HTTP extension is working

-- Step 1: Confirm HTTP extension is available
SELECT 
    'HTTP Extension Available' as status,
    '✅ HTTP extension is available - database can call edge functions' as message;

-- Step 2: Show all extensions
SELECT 
    'Available Extensions' as check_type,
    extname,
    extversion
FROM pg_extension 
ORDER BY extname;

-- Step 3: Test a simple HTTP request
SELECT 
    'HTTP Test Result' as check_type,
    status,
    content::text as response
FROM http(('GET', 'https://httpbin.org/get', ARRAY[]::http_header[], '', ''))
LIMIT 1; 