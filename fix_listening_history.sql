-- Fix listening_history table for Share Discovery feature
-- Run this in Supabase SQL Editor

-- Step 1: Add missing columns
ALTER TABLE listening_history 
ADD COLUMN IF NOT EXISTS share_type TEXT DEFAULT 'routine' CHECK (share_type IN ('routine', 'discovery', 'recommendation', 'favorite'));

ALTER TABLE listening_history 
ADD COLUMN IF NOT EXISTS share_message TEXT;

ALTER TABLE listening_history 
ADD COLUMN IF NOT EXISTS is_promoted BOOLEAN DEFAULT false;

-- Step 2: Add indexes
CREATE INDEX IF NOT EXISTS listening_history_share_type_idx ON listening_history(share_type);
CREATE INDEX IF NOT EXISTS listening_history_user_share_type_idx ON listening_history(user_id, share_type);

-- Step 3: Add UPDATE policy (drop if exists first to avoid conflicts)
DROP POLICY IF EXISTS "Users can update their own listening history." ON listening_history;
CREATE POLICY "Users can update their own listening history." ON listening_history
  FOR UPDATE USING (auth.uid() = user_id);

-- Step 4: Verify everything worked
SELECT 'Columns added successfully!' as status;

SELECT 
  column_name, 
  data_type, 
  is_nullable, 
  column_default
FROM information_schema.columns 
WHERE table_name = 'listening_history' 
  AND column_name IN ('share_type', 'share_message', 'is_promoted')
ORDER BY column_name; 