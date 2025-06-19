# Database Cleanup Guide

## Overview
This guide helps you safely remove unnecessary tables from your Snare database to match the cleaned-up implementation.

## What Tables Will Be Removed

### Tables to REMOVE (not used in current app):
- `communities` - Community functionality not implemented
- `community_members` - Community functionality not implemented  
- `community_messages` - Community functionality not implemented
- `artist_discussions` - Discussion functionality not implemented
- `discussion_comments` - Discussion functionality not implemented
- `discussion_likes` - Discussion functionality not implemented
- `listening_history_comments` - Comments functionality not implemented
- `listening_history_likes` - Likes functionality not implemented
- `generated_playlists` - Playlist generation not implemented
- `profile_sections` - Profile sections not implemented
- `user_listening_stats` - Stats functionality not implemented
- `favorite_songs` - Replaced by unified `user_favorites`
- `favorite_albums` - Replaced by unified `user_favorites`
- `favorite_artists` - Replaced by unified `user_favorites`

### Tables to KEEP (core functionality):
- `profiles` - User profiles
- `music_platforms` - Available music platforms
- `platform_connections` - User platform connections
- `songs` - Song information
- `listening_history` - User listening activity
- `user_favorites` - **NEW**: Unified favorites table
- `friends` - Friend relationships
- `conversations` - Direct message conversations
- `direct_messages` - Individual messages

## Cleanup Options

### Option 1: Safe Cleanup (Recommended)
Use `safe_database_cleanup.sql` for the safest approach:

1. **Go to your Supabase dashboard** → SQL Editor
2. **Copy and paste** the entire contents of `safe_database_cleanup.sql`
3. **Run the script**
4. **Review the output** - it will show you exactly what was removed

**Benefits:**
- ✅ Checks if tables exist before removing them
- ✅ Shows detailed progress and results
- ✅ Won't fail if tables don't exist
- ✅ Provides verification of what remains

### Option 2: Direct Cleanup
Use `cleanup_database.sql` for a more direct approach:

1. **Go to your Supabase dashboard** → SQL Editor
2. **Copy and paste** the entire contents of `cleanup_database.sql`
3. **Run the script**

**Note:** This script uses `DROP TABLE IF EXISTS` which is safe but less informative.

## Before Running Cleanup

### 1. Backup Your Data (Optional)
If you have important data in any of the tables being removed:

```sql
-- Create backups of any important data
CREATE TABLE backup_communities AS SELECT * FROM communities;
CREATE TABLE backup_community_messages AS SELECT * FROM community_messages;
-- etc.
```

### 2. Check Current Tables
Run this query first to see what you currently have:

```sql
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;
```

### 3. Verify No Dependencies
Make sure your app isn't currently using any of the tables being removed.

## Running the Cleanup

### Step 1: Choose Your Script
- **Use `safe_database_cleanup.sql`** for maximum safety
- **Use `cleanup_database.sql`** for quick cleanup

### Step 2: Execute in Supabase
1. Go to your Supabase project dashboard
2. Navigate to **SQL Editor**
3. Paste the chosen script
4. Click **Run**

### Step 3: Review Results
The safe script will show you:
- What tables existed before cleanup
- What was successfully removed
- What tables remain after cleanup
- Any unexpected tables or functions

## Expected Results

After cleanup, you should have exactly **9 core tables**:

1. `profiles`
2. `music_platforms`
3. `platform_connections`
4. `songs`
5. `listening_history`
6. `user_favorites`
7. `friends`
8. `conversations`
9. `direct_messages`

## Troubleshooting

### "Table doesn't exist" errors
- This is normal! The safe script will skip tables that don't exist
- These are just informational messages, not errors

### "Permission denied" errors
- Make sure you're running as the postgres user
- Check that you have the necessary permissions

### Unexpected tables remain
- The safe script will highlight any unexpected tables
- Review these and decide if they should be kept or removed manually

### Foreign key constraint errors
- The scripts use `CASCADE` to handle dependencies
- If you get constraint errors, the table might be referenced elsewhere

## Verification

After cleanup, run this query to verify you have the correct tables:

```sql
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;
```

You should see exactly the 9 core tables listed above.

## Next Steps

After cleanup:
1. **Test your app** to ensure everything still works
2. **Verify favorites functionality** works with the new `user_favorites` table
3. **Check that no errors** appear in your app logs
4. **Update any references** in your code if needed

## Safety Notes

- The cleanup scripts are designed to be safe
- They only remove tables that are not used in the current implementation
- Core functionality tables are never removed
- The safe script provides detailed feedback about what's happening

If you're unsure, start with the safe script and review the output before proceeding. 