# Like Functionality Implementation Guide

## Overview

This guide walks you through implementing comprehensive like functionality for comments and discovery posts, ensuring that notifications display with the correct profile pictures.

## What's Been Implemented

### ✅ Already Working
- **Discovery likes**: Full functionality with UI, service, and notifications
- **Comment likes**: Service exists and UI components use it
- **Notification display**: UI properly shows profile pictures when avatar URLs are present
- **Database structure**: Tables and triggers are defined

### 🔧 What's Been Fixed
- **CommentLikeService**: Now creates notifications with proper avatar URLs
- **Notification creation**: All like actions now include avatar URLs
- **Database triggers**: Enhanced to handle both review and discovery comment likes
- **Error handling**: Better duplicate like handling

## Setup Instructions

### 1. Database Setup

Run the comprehensive setup script to create all necessary tables and triggers:

```bash
# In your Supabase SQL editor, run:
# comprehensive_like_setup.sql
```

This script will:
- Create `comment_likes` table if it doesn't exist
- Create `discovery_likes` table if it doesn't exist  
- Set up proper RLS policies
- Create notification triggers
- Update existing notifications with avatar URLs

### 2. Fix Existing Notifications

If you have existing notifications missing avatar URLs, run:

```bash
# In your Supabase SQL editor, run:
# fix_notification_avatars.sql
```

### 3. Code Changes Applied

The following Swift files have been updated:

#### `CommentLikeService.swift`
- ✅ Now creates notifications with avatar URLs
- ✅ Handles both review and discovery comments
- ✅ Includes proper error handling for duplicates

#### `DiscoveryCommentService.swift`
- ✅ Enhanced notification creation
- ✅ Better error handling
- ✅ Proper avatar URL inclusion

#### `CommentService.swift`
- ✅ Simplified notification data structure
- ✅ Consistent avatar URL handling

## How It Works

### Comment Likes
1. User taps like button on a comment
2. `CommentLikeService.likeComment()` is called
3. Like is inserted into `comment_likes` table
4. Service determines if comment is from review or discovery
5. Creates notification with proper avatar URL
6. Notification appears in recipient's feed with profile picture

### Discovery Likes  
1. User taps like button on a discovery post
2. `DiscoveryService.likeDiscovery()` is called
3. Like is inserted into `discovery_likes` table
4. Database trigger automatically creates notification
5. Notification includes discovery owner and liker avatar URL

### Notification Display
1. `NotificationService` fetches notifications
2. `AvatarStack` component renders profile pictures
3. Multiple avatars are displayed for grouped notifications
4. Avatar URLs are automatically included in all new notifications

## Testing

### Test Comment Likes
1. Navigate to any review or discovery post
2. Tap like on a comment (not your own)
3. Check that the comment author receives a notification
4. Verify notification shows your profile picture

### Test Discovery Likes
1. Navigate to any discovery post (not your own)
2. Tap the like button
3. Check that the discovery author receives a notification
4. Verify notification shows your profile picture

### Test Notification Display
1. Navigate to notifications tab
2. Check that like notifications show profile pictures
3. Verify grouped notifications show multiple avatars
4. Tap notifications to ensure proper navigation

## Database Schema

### comment_likes
```sql
CREATE TABLE comment_likes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id),
    comment_id UUID NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, comment_id)
);
```

### discovery_likes
```sql
CREATE TABLE discovery_likes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id),
    discovery_id UUID NOT NULL REFERENCES discoveries(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, discovery_id)
);
```

## Notification Data Structure

All like notifications now include:
```json
{
  "reviewId": "uuid-string",
  "commentId": "uuid-string", // For comment likes
  "likerId": "uuid-string",
  "likerName": "Display Name",
  "likerAvatarUrl": "https://avatar-url.com/avatar.jpg",
  "commentContent": "Comment text...", // For comment likes
  "reviewType": "review" | "discovery"
}
```

## Architecture Notes

### Service Layer
- `CommentLikeService`: Handles all comment likes (both review and discovery)
- `DiscoveryService`: Handles discovery post likes
- `NotificationService`: Manages notification creation and display

### UI Layer
- `AvatarStack`: Displays single or multiple profile pictures
- `ProfileAvatar`: Individual avatar component with loading states
- `NotificationView`: Main notification display with grouping

### Database Layer
- Database triggers automatically create notifications
- RLS policies ensure proper access control
- Indexes optimize query performance

## Troubleshooting

### Notifications Not Showing Avatars
1. Run `fix_notification_avatars.sql` to update existing notifications
2. Ensure profile pictures are properly set in user profiles
3. Check that `avatar_url` field is not null in profiles table

### Like Buttons Not Working
1. Check that tables are created with proper constraints
2. Verify RLS policies allow authenticated users to create likes
3. Check for JavaScript errors in the console

### Database Connection Issues
1. Ensure Supabase connection is properly configured
2. Check that `AppConfig.swift` has correct Supabase URL and key
3. Verify that authenticated users have proper permissions

## Next Steps

1. **Run the database setup script** in your Supabase dashboard
2. **Test the functionality** with different user accounts
3. **Monitor notifications** to ensure avatars are displaying properly
4. **Consider adding push notifications** for real-time updates

The implementation now provides a complete like system with proper notifications and profile picture display. Users will see who liked their posts and comments with the correct profile pictures in their notification feed. 