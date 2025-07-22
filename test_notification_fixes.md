# Testing Notification Fixes

## Test Cases to Verify Fixes

### 1. Test Review Like Notifications
**Steps:**
1. Find a review from another user
2. Like the review
3. Check the logs - should see:
   - `[DEBUG] Review like created - notification will be handled by database trigger`
   - No more `keyNotFound` errors
4. Verify notification appears for the review author

**Expected Result:** ✅ No decoding errors, notification sent successfully

### 2. Test Repost Notifications
**Steps:**
1. Find a review from another user
2. Repost the review
3. Check the logs - should see:
   - `[DEBUG] RepostService: Repost created successfully`
   - No more `Failed to get original author ID` errors
4. Verify notification appears for the original author

**Expected Result:** ✅ No decoding errors, notification sent successfully

### 3. Test Profile Data Loading
**Steps:**
1. Navigate to any user profile
2. Check that profile data loads without errors
3. Navigate to the Replies tab
4. Verify reposts and comments load properly

**Expected Result:** ✅ No decoding errors, data loads correctly

### 4. Test Deep Linking
**Steps:**
1. Use a deep link to navigate to a review
2. Verify the review loads without errors
3. Check that all review data is displayed correctly

**Expected Result:** ✅ No decoding errors, review loads properly

## What Should Be Fixed

### Before (Errors):
```
❌ [SupabaseService] Failed to send review like notification: keyNotFound(CodingKeys(stringValue: "id", intValue: nil))
❌ [RepostService] Failed to get original author ID: keyNotFound(CodingKeys(stringValue: "id", intValue: nil))
❌ [RepostService] Could not find original author for repost
```

### After (Expected):
```
[DEBUG] Review like created - notification will be handled by database trigger
[DEBUG] RepostService: Repost created successfully
[DEBUG] RepostService: Notification sent to original author
```

## Files Modified in This Fix

1. **Snare/Services/SupabaseService.swift**
   - Fixed `sendReviewLikeNotification()` to select `id, user_id`

2. **Snare/Services/RepostService.swift**
   - Fixed `getOriginalAuthorId()` to select `id` field for all model types:
     - Reviews: `id, user_id`
     - Discoveries: `id, user_id`
     - Review Comments: `id, author_id`
     - Discovery Comments: `id, author_id`

## Root Cause Analysis

The issue was that all Swift models that conform to `Identifiable` require an `id` field for decoding, but our database queries were only selecting the specific fields we needed (like `user_id` or `author_id`) without including the `id` field. This caused the JSON decoder to fail when trying to decode the response into the model objects.

**Solution:** Always include the `id` field in database queries when decoding into model objects that have an `id` property. 