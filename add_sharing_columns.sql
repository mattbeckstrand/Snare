-- Add Sharing Columns to listening_history table
-- This script adds the missing columns needed for the Share Discovery feature

-- Add the new columns to listening_history table
ALTER TABLE listening_history 
ADD COLUMN IF NOT EXISTS share_type TEXT DEFAULT 'routine' CHECK (share_type IN ('routine', 'discovery', 'recommendation', 'favorite')),
ADD COLUMN IF NOT EXISTS share_message TEXT,
ADD COLUMN IF NOT EXISTS is_promoted BOOLEAN DEFAULT false;

-- Create indexes for better performance on share_type queries
CREATE INDEX IF NOT EXISTS listening_history_share_type_idx ON listening_history(share_type);
CREATE INDEX IF NOT EXISTS listening_history_user_share_type_idx ON listening_history(user_id, share_type);

-- Add RLS policy to allow users to UPDATE their own listening history
-- This is needed for the promoteToShare function
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies 
        WHERE tablename = 'listening_history' 
        AND policyname = 'Users can update their own listening history.'
    ) THEN
        CREATE POLICY "Users can update their own listening history." ON listening_history
          FOR UPDATE USING (auth.uid() = user_id);
        RAISE NOTICE 'Created UPDATE policy for listening_history';
    ELSE
        RAISE NOTICE 'UPDATE policy for listening_history already exists';
    END IF;
END $$;

-- Verify the changes
SELECT 
  column_name, 
  data_type, 
  is_nullable, 
  column_default
FROM information_schema.columns 
WHERE table_name = 'listening_history' 
  AND column_name IN ('share_type', 'share_message', 'is_promoted')
ORDER BY column_name;

-- Show current RLS policies
SELECT 
  schemaname, 
  tablename, 
  policyname, 
  cmd, 
  qual
FROM pg_policies 
WHERE tablename = 'listening_history'; 