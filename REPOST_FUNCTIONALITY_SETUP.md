# Repost Functionality Setup Guide

## Overview

This guide walks you through implementing repost functionality so that when someone reposts content, it shows up on their profile page's "Replies" tab.

## What's Been Implemented

### ✅ Database Layer
- **Reposts table**: Stores reposts of reviews, discoveries, and comments
- **RLS policies**: Proper security for authenticated users
- **Indexes**: Optimized for performance
- **Notifications**: Automatic notifications when content is reposted

### ✅ Service Layer
- **RepostService**: Handles all repost operations (create, delete, check status, count)
- **Profile integration**: Reply count now includes reposts
- **Error handling**: Proper error handling and optimistic UI updates

### ✅ UI Layer
- **Repost buttons**: Already exist with proper icons
- **Loading states**: Show progress indicators during operations
- **Replies tab**: Now shows both comments and reposts
- **RepostRowView**: New component to display reposts in profile

## Setup Instructions

### Step 1: Create the Database Table

Run the SQL script in your Supabase SQL editor:

```sql
-- Run: create_reposts_table.sql
```

This will:
- Create the `reposts` table with proper structure
- Set up RLS policies for security
- Create indexes for performance
- Set up notification triggers

### Step 2: Test the Database Setup

After running the SQL script, verify the table was created:

```sql
-- Check if table exists
SELECT EXISTS (
    SELECT FROM information_schema.tables 
    WHERE table_schema = 'public' 
    AND table_name = 'reposts'
) as table_exists;

-- Check table structure
SELECT 
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_schema = 'public' 
AND table_name = 'reposts'
ORDER BY ordinal_position;
```

### Step 3: Build and Test the App

1. **Build the app** - The new `RepostService.swift` and `RepostRowView.swift` files should compile
2. **Test repost functionality**:
   - Navigate to any discovery post
   - Tap the repost button (arrow.2.squarepath icon)
   - Check that the button shows loading state and updates
   - Verify the repost count increases

### Step 4: Test Profile Integration

1. **Check reply count**:
   - Go to your profile page
   - Look at the "Replies" tab number
   - It should now include both comments and reposts

2. **Check replies tab**:
   - Tap on the "Replies" tab
   - You should see both comments and reposts
   - Reposts should show with a green repost icon
   - Content should be sorted by date (newest first)

## How It Works

### Repost Flow
1. User taps repost button on content (review, discovery, or comment)
2. `RepostService.createRepost()` is called
3. Repost is inserted into `reposts` table
4. Database trigger creates notification for content owner
5. UI updates optimistically and refreshes data

### Profile Integration
1. Profile view models fetch both comment count and repost count
2. Reply count = comments + reposts
3. Replies tab shows both types of content
4. Content is sorted by creation date

### Notification System
1. When content is reposted, database trigger fires
2. Notification is created for the original content owner
3. Notification includes reposter's name and avatar
4. Notification appears in recipient's notification feed

## Database Schema

### reposts Table
```sql
CREATE TABLE public.reposts (
    id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id uuid NOT NULL REFERENCES profiles(id),
    content_type text NOT NULL CHECK (content_type IN ('review', 'discovery', 'comment')),
    content_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    UNIQUE(user_id, content_type, content_id)
);
```

### Content Types
- **review**: Repost of a user's review
- **discovery**: Repost of a discovery post
- **comment**: Repost of a comment (review or discovery)

## Testing Checklist

### Basic Functionality
- [ ] Repost button works on discovery posts
- [ ] Repost button works on review posts
- [ ] Repost button works on comments
- [ ] Repost count updates correctly
- [ ] Repost status persists after app restart

### Profile Integration
- [ ] Reply count includes reposts
- [ ] Replies tab shows reposts
- [ ] Reposts appear with correct styling
- [ ] Content is sorted by date
- [ ] Search works for reposts

### Error Handling
- [ ] Duplicate reposts are handled gracefully
- [ ] Network errors show proper fallback
- [ ] Loading states work correctly
- [ ] Optimistic updates revert on error

### Notifications
- [ ] Repost notifications are created
- [ ] Notifications show correct content
- [ ] Notifications include reposter info
- [ ] Self-reposts don't create notifications

## Troubleshooting

### Repost Button Not Working
1. Check that the database table was created successfully
2. Verify RLS policies allow authenticated users to insert
3. Check for JavaScript errors in the console
4. Ensure the user is authenticated

### Reply Count Not Updating
1. Check that both comment and repost counts are being fetched
2. Verify the cache is being cleared when needed
3. Check that the profile view model is refreshing

### Reposts Not Showing in Profile
1. Verify the RepostService is returning data
2. Check that the RepliesView is loading both comments and reposts
3. Ensure the sorting logic is working correctly

### Database Connection Issues
1. Check Supabase connection configuration
2. Verify the reposts table exists
3. Check RLS policies are correct
4. Ensure proper permissions are granted

## Next Steps

### Additional Features to Consider
1. **Repost analytics**: Track repost trends
2. **Repost feed**: Show reposts in main feed
3. **Repost notifications**: Allow users to disable repost notifications
4. **Repost sharing**: Allow sharing of reposts
5. **Repost comments**: Allow comments on reposts

### Performance Optimizations
1. **Caching**: Add caching for repost data
2. **Pagination**: Implement proper pagination for large repost lists
3. **Lazy loading**: Load repost content on demand
4. **Background sync**: Sync repost data in background

## Files Modified

### New Files
- `create_reposts_table.sql` - Database setup script
- `Snare/Services/RepostService.swift` - Repost service
- `Snare/Views/Components/RepostRowView.swift` - Repost display component

### Modified Files
- `Snare/ViewModels/ProfileViewModel.swift` - Updated reply count logic
- `Snare/ViewModels/UserProfileViewModel.swift` - Updated reply count logic
- `Snare/Views/ProfileView.swift` - Updated RepliesView to include reposts
- `Snare/Views/Components/FeedDiscoveryCard.swift` - Updated repost button functionality

## Architecture Notes

### Service Layer
- `RepostService`: Centralized repost operations
- `ProfileViewModel`: Manages profile data including reply counts
- `UserProfileViewModel`: Manages other user profile data

### UI Layer
- `RepostRowView`: Displays individual reposts
- `RepliesView`: Shows combined comments and reposts
- `FeedDiscoveryCard`: Repost button implementation

### Database Layer
- `reposts` table: Stores all repost data
- Database triggers: Handle notifications automatically
- RLS policies: Ensure proper access control

## Success Criteria

The repost functionality is working correctly when:

1. ✅ Users can repost reviews, discoveries, and comments
2. ✅ Repost buttons show proper loading states
3. ✅ Repost counts update correctly
4. ✅ Reposts appear in the user's profile "Replies" tab
5. ✅ Reply count includes both comments and reposts
6. ✅ Notifications are sent when content is reposted
7. ✅ Error handling works gracefully
8. ✅ Performance is acceptable

## Support

If you encounter issues during setup:

1. Check the troubleshooting section above
2. Verify all SQL scripts ran successfully
3. Check that all Swift files compile without errors
4. Test with a fresh app install if needed
5. Review the database logs for any errors 