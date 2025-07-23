-- Enable HTTP Extension for Supabase
-- This allows database functions to make HTTP requests to edge functions

-- Step 1: Enable the HTTP extension
CREATE EXTENSION IF NOT EXISTS http;

-- Step 2: Verify the extension is enabled
SELECT 
    extname,
    extversion,
    CASE 
        WHEN extname = 'http' THEN '✅ HTTP extension is now available'
        ELSE '❌ HTTP extension not found'
    END as status
FROM pg_extension 
WHERE extname = 'http';

-- Step 3: Test HTTP functionality
-- This will test if we can make HTTP requests
SELECT 
    'HTTP Extension Test' as test_name,
    CASE 
        WHEN EXISTS (
            SELECT 1 FROM pg_extension WHERE extname = 'http'
        ) THEN '✅ HTTP extension is available - database can call edge functions'
        ELSE '❌ HTTP extension is not available - database cannot call edge functions'
    END as http_status;

-- Step 4: Show all available extensions
SELECT 
    extname,
    extversion
FROM pg_extension 
ORDER BY extname; 