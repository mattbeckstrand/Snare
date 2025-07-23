-- Fix Device Tokens Table Structure
-- This script will check and fix the user_device_tokens table

-- Step 1: Check current table structure
SELECT 
    'CURRENT_STRUCTURE' as check_type,
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_name = 'user_device_tokens'
ORDER BY ordinal_position;

-- Step 2: Add missing columns if they don't exist
DO $$
BEGIN
    -- Add platform column if it doesn't exist
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'user_device_tokens' AND column_name = 'platform'
    ) THEN
        ALTER TABLE user_device_tokens ADD COLUMN platform TEXT NOT NULL DEFAULT 'ios';
        RAISE NOTICE '✅ Added platform column to user_device_tokens table';
    ELSE
        RAISE NOTICE '✅ Platform column already exists';
    END IF;
    
    -- Add is_active column if it doesn't exist
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'user_device_tokens' AND column_name = 'is_active'
    ) THEN
        ALTER TABLE user_device_tokens ADD COLUMN is_active BOOLEAN NOT NULL DEFAULT true;
        RAISE NOTICE '✅ Added is_active column to user_device_tokens table';
    ELSE
        RAISE NOTICE '✅ is_active column already exists';
    END IF;
    
    -- Add updated_at column if it doesn't exist
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'user_device_tokens' AND column_name = 'updated_at'
    ) THEN
        ALTER TABLE user_device_tokens ADD COLUMN updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();
        RAISE NOTICE '✅ Added updated_at column to user_device_tokens table';
    ELSE
        RAISE NOTICE '✅ updated_at column already exists';
    END IF;
END $$;

-- Step 3: Verify the table structure after fixes
SELECT 
    'FINAL_STRUCTURE' as check_type,
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_name = 'user_device_tokens'
ORDER BY ordinal_position;

-- Step 4: Check if the table has any data
SELECT 
    'DATA_CHECK' as check_type,
    COUNT(*) as total_records,
    COUNT(DISTINCT user_id) as unique_users
FROM user_device_tokens; 