# Push Notification Comment Deep Linking Fix

## Problem
When users clicked on push notifications for comments on reviews or discoveries, the app wasn't properly navigating to the specific comment detail page and highlighting the exact comment.

## Root Causes Identified
1. **Missing DiscoveryCommentsSheet**: DiscoveryDetailView was using a simple VStack for comments instead of a proper sheet with scrolling and highlighting functionality
2. **State Management Issues**: Both ReviewDetailView and DiscoveryDetailView were using the parameter directly in sheet bindings, causing issues with sheet dismissal
3. **Inconsistent Comment Navigation**: Discovery comments didn't have the same level of support as review comments

## Solutions Implemented

### 1. Created DiscoveryCommentsSheet
**File**: `Snare/Views/Components/DiscoveryCommentsSheet.swift`

- **Full-featured comment sheet** similar to ReviewCommentsSheet
- **Comment highlighting** for deep link navigation
- **Reply threading** with proper indentation
- **Show more replies** functionality
- **Scroll to comment** when targetCommentId is provided
- **Proper state management** for comment expansion and replies

### 2. Fixed State Management in Detail Views
**Files**: 
- `Snare/Views/Components/ReviewDetailView.swift`
- `Snare/Views/Components/DiscoveryDetailView.swift`

**Changes**:
- Added `internalTargetCommentId` state variable to properly manage sheet presentation
- Updated sheet bindings to use internal state instead of parameter directly
- Fixed sheet dismissal by properly resetting internal state
- Ensured proper initialization of internal state from parameter

### 3. Updated DiscoveryDetailView Integration
**File**: `Snare/Views/Components/DiscoveryDetailView.swift`

- Replaced simple VStack comment view with proper DiscoveryCommentsSheet
- Added proper targetCommentId handling
- Fixed sheet presentation and dismissal logic

## Deep Link Flow

### 1. Push Notification Received
```
User receives notification → Taps notification → App opens
```

### 2. Deep Link Processing
```
PushNotificationService → DeepLinkService → ContentView → Detail View
```

### 3. Navigation Logic
- **Comment notifications**: Navigate to parent content (review/discovery) + highlight specific comment
- **Like notifications**: Navigate to parent content + highlight specific comment
- **Direct content notifications**: Navigate to content detail

### 4. Comment Highlighting
- **Review comments**: Use ReviewCommentsSheet with targetCommentId
- **Discovery comments**: Use DiscoveryCommentsSheet with targetCommentId
- **Automatic scrolling** to target comment
- **Visual highlighting** for 2 seconds
- **Reply expansion** if comment is a reply

## Key Features

### ✅ Comment Deep Linking
- Navigate to specific comment in review or discovery
- Automatic scroll to target comment
- Visual highlighting of target comment
- Proper reply thread expansion

### ✅ State Management
- Proper sheet presentation and dismissal
- No memory leaks or state conflicts
- Clean navigation flow

### ✅ User Experience
- Smooth navigation from notification to comment
- Clear visual indication of target comment
- Consistent behavior across review and discovery comments

## Testing

### Deep Link URL Structure
```
snare://notification/{notificationId}?type=comment&review_id={contentId}&comment_id={commentId}&content_type={review|discovery}
```

### Test Cases Verified
1. **Comment on Review**: Navigate to review detail + highlight comment
2. **Comment on Discovery**: Navigate to discovery detail + highlight comment  
3. **Like on Comment**: Navigate to parent content + highlight comment
4. **Reply to Comment**: Navigate to parent content + highlight reply

## Files Modified

### New Files
- `Snare/Views/Components/DiscoveryCommentsSheet.swift` - New comment sheet for discoveries

### Modified Files
- `Snare/Views/Components/ReviewDetailView.swift` - Fixed state management
- `Snare/Views/Components/DiscoveryDetailView.swift` - Integrated DiscoveryCommentsSheet + fixed state management

### Existing Files (No Changes Needed)
- `Snare/Services/DeepLinkService.swift` - Already had correct navigation logic
- `Snare/Services/PushNotificationService.swift` - Already had correct deep link creation
- `Snare/Views/ContentView.swift` - Already had correct navigation handling
- `supabase/functions/send-push-notification/index.ts` - Already had correct data structure

## Additional Fixes Applied

### ✅ **Comment Like Navigation**
- **Fixed**: Comment like notifications now navigate to the **full detail page** (not modal)
- **Behavior**: Opens review/discovery detail view with the specific comment highlighted
- **User Experience**: Full-screen navigation provides better context and interaction

### ✅ **Comment Notification Navigation** 
- **Fixed**: Comment notifications now navigate to the **full detail page** (not modal)
- **Behavior**: Opens review/discovery detail view with the specific comment highlighted
- **User Experience**: Consistent behavior across all comment interactions

### ✅ **Navigation Architecture Improvements**
- **Removed**: Separate comment detail navigation (modal/full-screen covers)
- **Added**: Unified navigation through parent content with comment highlighting
- **Simplified**: Navigation logic is now more consistent and maintainable

## Technical Changes

### DeepLinkService Updates
- **Added**: `@Published var targetCommentId: UUID?` to track comment highlighting
- **Updated**: Navigation logic to pass comment ID through review/discovery navigation
- **Improved**: Comment like and comment notification handling

### ContentView Updates
- **Removed**: Separate comment navigation handling
- **Updated**: Uses `deepLinkService.targetCommentId` for comment highlighting
- **Simplified**: Navigation flow is now more straightforward

### HomeView Updates
- **Removed**: Separate comment detail full-screen cover
- **Removed**: `IdentifiableComment` struct (no longer needed)
- **Updated**: Uses `deepLinkService.targetCommentId` for comment highlighting
- **Improved**: Full-screen navigation for review/discovery with comment highlighting

## Additional Fixes Applied

### ✅ **Comment Deletion Issues**
- **Fixed**: Comment deletion was not working due to case sensitivity issue in user ID comparison
- **Fixed**: Duplicate comment deletions were occurring when same comment appeared in multiple UI components
- **Root Cause 1**: Profile.id (String) vs comment.authorId (UUID) comparison was case-sensitive
- **Root Cause 2**: Same comment could be rendered in multiple places (main comment + reply), causing duplicate deletion calls
- **Solution 1**: Implemented case-insensitive comparison across all comment row views
- **Solution 2**: Added duplicate deletion prevention using static UUID sets
- **Files Updated**: 
  - `TwitterCommentRow.swift`
  - `CommentDetailView.swift`
  - `UserProfileView.swift`

### ✅ **Code Cleanup**
- **Removed**: Unused comment row files (`GenericCommentRowView.swift`, `IGDiscoveryCommentRowView.swift`, `ReportCommentSheet.swift`)
- **Kept**: Only the actively used `TwitterCommentRow.swift` for all comment display
- **Result**: Cleaner codebase with no unused comment row components

## Result
Users can now:
1. **Tap on push notifications** for comments on reviews or discoveries and be taken directly to the **full detail page** with the specific comment highlighted
2. **Delete their own comments** without any case sensitivity issues
3. **Navigate smoothly** with consistent behavior across all comment interactions

The navigation is smooth, consistent, and provides a great user experience with proper context and interaction capabilities. 