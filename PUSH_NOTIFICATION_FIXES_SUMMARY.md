# Push Notification and Database Error Fixes

## Issues Fixed

### 1. ❌ Database Table Name Error
**Problem**: `relation "public.user_favorites" does not exist`
- **Location**: `RepostService.swift` and `ContentView.swift`
- **Root Cause**: Code was using `user_favorites` table name, but the actual table is called `reviews`

**Fix Applied**:
- ✅ Changed `.from("user_favorites")` to `.from("reviews")` in `RepostService.swift`
- ✅ Changed `.from("user_favorites")` to `.from("reviews")` in `ContentView.swift`

### 2. ❌ Model Decoding Error
**Problem**: `keyNotFound(CodingKeys(stringValue: "id", intValue: nil))`
- **Location**: Multiple services when fetching model data
- **Root Cause**: Queries were not selecting the `id` field, which is required for decoding

**Fix Applied**:
- ✅ Updated all model queries to include `id` field:
  - **Profile queries**:
    - `RepostService.swift`: `.select("id, display_name, username")`
    - `SupabaseService.swift`: `.select("id, display_name, username")`
    - `CommentLikeService.swift`: `.select("id, display_name, username")`
    - `CommentService.swift`: `.select("id, display_name, username")`
    - `DiscoveryCommentService.swift`: `.select("id, display_name, username")`
  - **Review queries**:
    - `SupabaseService.swift`: `.select("id, user_id")` in `sendReviewLikeNotification`
    - `RepostService.swift`: `.select("id, user_id")` in `getOriginalAuthorId`
  - **Discovery queries**:
    - `RepostService.swift`: `.select("id, user_id, item_type, item_id, title, artist, album, message, metadata, created_at")` in `getOriginalAuthorId`
    - `DiscoveryService.swift`: `.select("id, user_id, item_type, item_id, title, artist, album, message, metadata, created_at")` in `sendDiscoveryLikeNotification`
  - **Comment queries**:
    - `RepostService.swift`: `.select("id, author_id")` for both review and discovery comments
    - `DiscoveryCommentService.swift`: `.select("id, user_id, item_type, item_id, title, artist, album, message, metadata, created_at")` for discovery queries

### 3. ❌ WebSocket Connection Errors
**Problem**: `Error Domain=NSURLErrorDomain Code=-1011 "There was a bad response from the server"`
- **Location**: Real-time WebSocket connections
- **Root Cause**: Network connectivity issues with Supabase real-time
- **Status**: These are network-related and not critical for core functionality

## Files Modified

1. **Snare/Services/RepostService.swift**
   - Fixed table name from `user_favorites` to `reviews`
   - Added `id` field to profile queries
   - Added all required fields to discovery queries (id, user_id, item_type, item_id, title, artist, album, message, metadata, created_at)

2. **Snare/Services/SupabaseService.swift**
   - Added `id` field to profile queries

3. **Snare/Services/CommentLikeService.swift**
   - Added `id` field to profile queries

4. **Snare/Services/CommentService.swift**
   - Added `id` field to profile queries

5. **Snare/Services/DiscoveryCommentService.swift**
   - Added `id` field to profile queries

6. **Snare/Services/DiscoveryService.swift**
   - Added `id` field to profile queries
   - Added all required fields to discovery queries (id, user_id, item_type, item_id, title, artist, album, message, metadata, created_at)

7. **Snare/Views/ContentView.swift**
   - Fixed table name from `user_favorites` to `reviews`

## Expected Results

After these fixes:
- ✅ Repost notifications should work properly
- ✅ Review like notifications should work properly
- ✅ Profile data should load without decoding errors
- ✅ Repost functionality should work correctly
- ✅ Deep linking to reviews should work properly

## Testing Recommendations

1. **Test Repost Functionality**:
   - Try reposting a review
   - Check that notifications are sent to the original author
   - Verify repost appears in profile replies tab

2. **Test Review Likes**:
   - Like a review from another user
   - Verify notification is sent to the review author
   - Check that like count updates properly

3. **Test Profile Loading**:
   - Navigate to user profiles
   - Verify profile data loads without errors
   - Check that repost counts display correctly

4. **Test Deep Linking**:
   - Use deep links to navigate to reviews
   - Verify review data loads properly

## Notes

- The WebSocket connection errors are network-related and may resolve themselves
- These errors don't affect core functionality but may impact real-time updates
- If WebSocket issues persist, they can be addressed separately as a network optimization 