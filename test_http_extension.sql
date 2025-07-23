-- Test HTTP Extension
-- This will tell us if the database can make HTTP requests

-- Step 1: Check if HTTP extension is available
SELECT 
    'HTTP Extension Status' as check_type,
    CASE 
        WHEN EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'http') THEN '✅ HTTP extension is available'
        ELSE '❌ HTTP extension is NOT available'
    END as status;

-- Step 2: Test a simple HTTP request (if extension is available)
-- This will test if we can make HTTP requests at all
SELECT 
    'HTTP Test' as check_type,
    CASE 
        WHEN EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'http') THEN 
            (SELECT content::text FROM http(('GET', 'https://httpbin.org/get', ARRAY[]::http_header[], '', '')))
        ELSE 'HTTP extension not available - cannot test'
    END as http_test_result;

-- Step 3: Show all available extensions
SELECT 
    'Available Extensions' as check_type,
    extname,
    extversion
FROM pg_extension 
ORDER BY extname; 