# Like Functionality Troubleshooting Guide

## 🔍 Root Causes Identified

The like functionality wasn't working due to **database schema mismatches** between the Swift code expectations and the actual database structure. Here are the specific issues:

### 1. **comment_likes Table Structure Mismatch**
**Problem**: The database schema had:
- Primary key: `(comment_id, user_id)` (composite key)
- No `id` column

**Swift Code Expected**:
- Primary key: `id` (UUID)
- Unique constraint on `(user_id, comment_id)`

**Impact**: All comment like operations failed because the Swift code was trying to insert records with an `id` field that didn't exist in the database.

### 2. **Foreign Key Constraint Too Restrictive**
**Problem**: The `comment_likes.comment_id` foreign key constraint only referenced `review_comments(id)`, but the app also has `discovery_comments`.

**Impact**: Discovery comments could not be liked because the foreign key constraint prevented inserting likes for discovery comment IDs.

### 3. **Discovery Comments Like Support Missing**
**Problem**: The database schema didn't properly support liking discovery comments.

**Impact**: Users couldn't like comments on discovery posts.

## 🔧 Solutions Implemented

### 1. **Fixed comment_likes Table Structure**
```sql
-- Added id column for primary key
ALTER TABLE public.comment_likes ADD COLUMN id uuid DEFAULT uuid_generate_v4();

-- Updated primary key structure
ALTER TABLE public.comment_likes DROP CONSTRAINT comment_likes_pkey;
ALTER TABLE public.comment_likes ADD CONSTRAINT comment_likes_pkey PRIMARY KEY (id);

-- Added unique constraint for the original composite key
ALTER TABLE public.comment_likes ADD CONSTRAINT comment_likes_unique_user_comment UNIQUE (user_id, comment_id);
```

### 2. **Removed Restrictive Foreign Key Constraint**
```sql
-- Removed the constraint that only allowed review_comments
ALTER TABLE public.comment_likes DROP CONSTRAINT comment_likes_comment_id_fkey;

-- Added validation function to check both tables
CREATE OR REPLACE FUNCTION validate_comment_id(comment_uuid uuid)
RETURNS boolean AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM public.review_comments WHERE id = comment_uuid) OR
       EXISTS (SELECT 1 FROM public.discovery_comments WHERE id = comment_uuid) THEN
        RETURN TRUE;
    ELSE
        RETURN FALSE;
    END IF;
END;
$$ LANGUAGE plpgsql;

-- Added check constraint for validation
ALTER TABLE public.comment_likes ADD CONSTRAINT comment_likes_valid_comment_id 
    CHECK (validate_comment_id(comment_id));
```

### 3. **Updated Swift Services**
- **CommentLikeService**: Now inserts data as dictionary instead of struct
- **DiscoveryCommentService**: Fixed to use correct database insert format
- **CommentService**: Updated to match new format

### 4. **Enhanced Discovery Likes**
- Ensured `discovery_likes` table exists with correct structure
- Added proper notifications with avatar URLs
- Set up database triggers for automatic notification creation

## 🧪 Testing the Fix

### Test Comment Likes
1. **Review Comments**: Go to any review and like a comment
2. **Discovery Comments**: Go to any discovery post and like a comment
3. **Verify**: Check that notifications appear with correct profile pictures

### Test Discovery Likes
1. **Discovery Posts**: Go to any discovery post and like it
2. **Verify**: Check that the discovery owner gets a notification with your profile picture

### Test Notification Display
1. **Notifications Tab**: Check that like notifications show profile pictures
2. **Grouped Notifications**: Verify multiple likes show stacked avatars
3. **Navigation**: Tap notifications to ensure proper deep linking

## 📊 Database Schema After Fix

### comment_likes Table
```sql
CREATE TABLE public.comment_likes (
    id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
    comment_id uuid NOT NULL,
    user_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT comment_likes_unique_user_comment UNIQUE (user_id, comment_id),
    CONSTRAINT comment_likes_valid_comment_id CHECK (validate_comment_id(comment_id))
);
```

### discovery_likes Table
```sql
CREATE TABLE public.discovery_likes (
    id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id uuid NOT NULL,
    discovery_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT discovery_likes_unique_user_discovery UNIQUE (user_id, discovery_id),
    CONSTRAINT discovery_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES profiles(id),
    CONSTRAINT discovery_likes_discovery_id_fkey FOREIGN KEY (discovery_id) REFERENCES discoveries(id)
);
```

## 🚀 Installation Instructions

### 1. Run Database Migration
Execute the comprehensive fix script in your Supabase SQL editor:
```sql
-- Run: complete_like_functionality_fix.sql
```

### 2. Verify Installation
The script includes verification queries that will show:
- Table structures
- Data counts
- Sample notifications with avatars

### 3. Test the App
- Build and run the app
- Test liking comments and discovery posts
- Check notifications for correct profile pictures

## 🔍 Debugging Tips

### If Comment Likes Still Don't Work
1. **Check Database Logs**: Look for constraint violations or foreign key errors
2. **Verify Table Structure**: Ensure the `comment_likes` table has the correct columns
3. **Check RLS Policies**: Ensure authenticated users can insert/delete likes

### If Discovery Likes Don't Work
1. **Verify discovery_likes Table**: Ensure it exists and has proper structure
2. **Check Foreign Keys**: Ensure discovery_id references exist
3. **Test Notifications**: Verify database triggers are firing

### If Notifications Don't Show Avatars
1. **Check Profile Pictures**: Ensure users have `avatar_url` set in profiles
2. **Run Avatar Fix Script**: Execute `fix_notification_avatars.sql`
3. **Verify Notification Data**: Check that notifications have `likerAvatarUrl` field

## 📈 Performance Considerations

### Indexes Added
- `comment_likes_user_id_idx` - For user-specific queries
- `comment_likes_comment_id_idx` - For comment-specific queries
- `discovery_likes_user_id_idx` - For user-specific discovery queries
- `discovery_likes_discovery_id_idx` - For discovery-specific queries

### Database Triggers
- `create_discovery_like_notification_trigger` - Automatically creates notifications for discovery likes
- Minimal performance impact due to efficient queries

## 🔒 Security Notes

### Row Level Security (RLS)
- All like tables have RLS enabled
- Users can only create/delete their own likes
- All users can view likes (public data)

### Validation
- `validate_comment_id()` function ensures comment IDs exist
- Foreign key constraints prevent orphaned records
- Unique constraints prevent duplicate likes

## 📝 Code Changes Summary

### Services Updated
- **CommentLikeService.swift**: Fixed database insert format
- **DiscoveryCommentService.swift**: Fixed database insert format  
- **CommentService.swift**: Fixed database insert format

### Database Changes
- **comment_likes**: Added `id` column, updated constraints
- **discovery_likes**: Ensured proper structure
- **Functions**: Added validation and notification functions
- **Triggers**: Added automatic notification creation

The like functionality should now work correctly for both comments and discovery posts, with proper notifications displaying the correct profile pictures! 