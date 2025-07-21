# Enhanced Notification System Setup Guide

## Overview

This guide will help you set up the enhanced notification system that works like Instagram and X, with comprehensive notifications for likes, comments, reposts, and follows, plus deep linking to specific content.

## ✅ What's Been Implemented

### 1. Enhanced UI (Instagram/X Style)
- **Modern notification layout** with better typography and spacing
- **Profile picture avatars** with proper stacking for multiple users
- **Unread indicators** with blue accent bars
- **Action buttons** for follow requests
- **Improved visual hierarchy** and better contrast
- **Settings button** in header (ready for future implementation)

### 2. Comprehensive Database Triggers
- **Repost notifications** - Triggers when content is reposted
- **Follow notifications** - Triggers when someone follows you
- **Like notifications** - Enhanced triggers for reviews, discoveries, and comments
- **Comment notifications** - Enhanced triggers for direct comments and replies
- **Self-action filtering** - Prevents notifications for your own actions

### 3. Enhanced Deep Linking
- **Review navigation** - Direct navigation to specific reviews
- **Discovery navigation** - Direct navigation to specific discoveries
- **Comment navigation** - Direct navigation to comment threads
- **Profile navigation** - Direct navigation to user profiles
- **Repost navigation** - Direct navigation to reposted content

### 4. Real-time Notifications
- **Supabase Realtime** integration for instant notifications
- **Push notification support** with custom actions
- **Badge count management** with automatic updates
- **Grouped notifications** to prevent spam

## 🚀 Setup Instructions

### Step 1: Database Setup

1. **Run the database triggers script**:
   ```bash
   # Copy the contents of database_notification_triggers.sql
   # and run it in your Supabase SQL editor
   ```

2. **Verify the triggers are created**:
   ```sql
   -- Check if triggers exist
   SELECT trigger_name, event_manipulation, event_object_table 
   FROM information_schema.triggers 
   WHERE trigger_name LIKE '%notification%';
   ```

3. **Test the triggers**:
   ```sql
   -- Test repost trigger
   INSERT INTO reposts (user_id, content_type, content_id) 
   VALUES ('your-user-id', 'review', 'test-review-id');
   
   -- Test follow trigger
   INSERT INTO follows (follower_id, following_id) 
   VALUES ('follower-id', 'following-id');
   ```

### Step 2: App Configuration

1. **Ensure NotificationService is properly configured**:
   - Check that `NotificationService.shared` is initialized
   - Verify Supabase connection is working
   - Test real-time subscription

2. **Test the enhanced UI**:
   - Open the app and navigate to notifications
   - Verify the new Instagram/X style layout
   - Test the follow requests toggle
   - Check that profile pictures display correctly

3. **Test deep linking**:
   - Use the Deep Link Test interface in Settings
   - Test each notification type
   - Verify navigation works correctly

### Step 3: Testing the Complete Flow

1. **Create test notifications**:
   ```swift
   // In NotificationView, use the debug function
   await createTestNotifications()
   ```

2. **Test real notifications**:
   - Like someone's review/discovery/comment
   - Comment on someone's content
   - Repost someone's content
   - Follow someone

3. **Test deep linking**:
   - Tap on notifications
   - Verify navigation to correct content
   - Check that notifications are marked as read

## 🔧 Configuration Options

### Notification Types Supported

| Type | Description | Deep Link Destination |
|------|-------------|----------------------|
| `like` | Someone liked your content | Review/Discovery detail or comment thread |
| `comment` | Someone commented on your content | Comment thread or review/discovery detail |
| `follow` | Someone followed you | User profile |
| `repost` | Someone reposted your content | Original content detail |
| `message` | Direct message (future) | Messages view |
| `listeningActivity` | Listening activity (future) | Activity feed |

### Deep Link URL Structure

```
snare://notification/{notification-id}?type={type}&reviewId={reviewId}&commentId={commentId}&followerId={followerId}&contentId={contentId}&contentType={contentType}
```

### Example URLs

- **Like notification**: `snare://notification/123?type=like&reviewId=review-456`
- **Comment notification**: `snare://notification/123?type=comment&reviewId=review-456&commentId=comment-789`
- **Follow notification**: `snare://notification/123?type=follow&followerId=user-456`
- **Repost notification**: `snare://notification/123?type=repost&contentId=content-789&contentType=review`

## 🎨 UI Customization

### Colors and Styling

The notification system uses system colors for consistency:

- **Primary text**: `.primary`
- **Secondary text**: `.secondary`
- **Background**: `.systemBackground`
- **Grouped background**: `.systemGroupedBackground`
- **Accent color**: `.blue` (for unread indicators and buttons)

### Typography

- **Header**: 28pt, bold
- **Notification text**: 15pt, regular
- **Time ago**: 13pt, regular
- **Button text**: 14pt, semibold

### Avatar Sizing

- **Single avatar**: 44x44pt
- **Two avatars**: 32x32pt each, overlapped
- **Three+ avatars**: 28x28pt each, overlapped

## 🔍 Debugging

### Console Logs

The system includes comprehensive logging:

- `🔔 [NotificationView]`: Notification view interactions
- `🔗 [DeepLinkService]`: Deep link processing
- `🔗 [ContentView]`: Navigation handling
- `[DEBUG]`: Database trigger operations

### Common Issues

1. **Notifications not appearing**:
   - Check database triggers are installed
   - Verify RLS policies are correct
   - Check real-time subscription

2. **Deep links not working**:
   - Verify URL structure is correct
   - Check that data is being passed properly
   - Ensure navigation state is being set

3. **UI not updating**:
   - Check that @Published properties are being updated
   - Verify MainActor usage for UI updates
   - Check for any blocking operations

### Testing Checklist

- [ ] Database triggers installed and working
- [ ] Real-time notifications received
- [ ] UI displays correctly with new styling
- [ ] Deep links navigate to correct content
- [ ] Notifications are marked as read when tapped
- [ ] Badge count updates correctly
- [ ] Follow requests show action buttons
- [ ] Profile pictures display correctly
- [ ] Grouped notifications work properly

## 🚀 Next Steps

### Future Enhancements

1. **Notification Settings**:
   - Allow users to control notification types
   - Add notification frequency controls
   - Implement quiet hours

2. **Quick Actions**:
   - Like back button
   - Reply button for comments
   - Follow back button

3. **Rich Notifications**:
   - Show content previews
   - Include song/album artwork
   - Add notification sounds

4. **Analytics**:
   - Track notification engagement
   - Monitor deep link success rates
   - Analyze user behavior

### Performance Optimizations

1. **Caching**:
   - Cache notification data
   - Implement pagination for large lists
   - Optimize avatar loading

2. **Background Processing**:
   - Process notifications in background
   - Implement smart grouping
   - Add notification batching

## 📞 Support

If you encounter any issues:

1. Check the console logs for error messages
2. Verify database triggers are installed correctly
3. Test with the Deep Link Test interface
4. Ensure all dependencies are up to date

The enhanced notification system is now ready to provide a world-class user experience similar to Instagram and X! 