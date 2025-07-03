# Review System Fixes

## Issues Found and Fixed

### 1. Missing Review Functionality in DiscoverView ✅ FIXED

**Problem**: Users could see recently played songs in two places:
- **HomeView**: Properly implemented with review functionality 
- **DiscoverView**: Missing review functionality - songs only showed visual animation when tapped but no way to review them

**Solution**: 
- Added `SongPreviewModal` functionality to `DiscoverView`
- Added `selectedSongForPreview` state variable
- Wrapped `RecentlyPlayedSongCard` in Button that opens the preview modal
- Now both locations have consistent review functionality

**Files Changed**:
- `Snare/Views/DiscoverView.swift`

### 2. Critical Database Schema Issues ✅ FIXED

**Problem**: The `user_favorites` table was missing essential columns and constraints:
- Missing `rating` column (reviews need ratings)
- Missing `title`, `artist`, `album` columns (needed for display without joins)  
- Missing `item_metadata` column (for additional song data)
- Missing unique constraint `(user_id, item_type, item_id)` that upsert operations expect

**Without these fixes**:
- Reviews couldn't store ratings
- Upsert operations were creating duplicate entries instead of updating existing ones
- Feed couldn't properly display review data

**Solution**:
- Updated `database_setup.sql` with complete schema
- Created `migration_fix_user_favorites.sql` to update existing databases
- Added proper indexes for performance

**Files Changed**:
- `database_setup.sql`
- `migration_fix_user_favorites.sql` (new file)

### 3. Database Migration Required ⚠️ ACTION NEEDED

**You need to run the migration script**:

1. Open your Supabase dashboard
2. Go to SQL Editor  
3. Copy and paste the contents of `migration_fix_user_favorites.sql`
4. Click "Run" to execute the migration

This will:
- Add missing columns to your existing `user_favorites` table
- Remove any duplicate records (keeping the most recent)
- Add the required unique constraint
- Add performance indexes

## How the Review System Works (After Fixes)

### 1. Review Submission Flow
```
User taps recently played song → SongPreviewModal opens → "Add Review" button → 
SongDetailView opens → User adds review/rating → ReviewManager.updateReview() →
ReviewService.updateSongReviewAndRating() → Supabase upsert to user_favorites →
NotificationCenter.refreshHomeFeed → HomeViewModel.fetchFollowingActivity() →
Reviews appear in feed
```

### 2. Feed Display Logic
- Reviews are fetched with user profiles via JOIN: `"*, user:profiles!user_id(*), song:songs!item_id(*)"`
- Only meaningful reviews are shown (have review text OR rating > 0)
- Reviews are mixed with listening activity and sorted by timestamp

### 3. Database Structure
```sql
user_favorites:
- id (UUID, primary key)
- user_id (UUID, foreign key to profiles)  
- item_type ('song', 'album', 'artist')
- item_id (TEXT, stores UUID as string for songs)
- rating (INTEGER 1-5, nullable)
- review (TEXT, nullable) 
- title, artist, album (TEXT, for display)
- item_metadata (TEXT, JSON for additional data)
- created_at (TIMESTAMP)
- UNIQUE(user_id, item_type, item_id) -- Critical for upserts!
```

## Testing the Fixes

### 1. Test Recently Played Review Functionality
- Open the Discover tab
- Tap on any recently played song
- Verify `SongPreviewModal` opens with "Add Review" button
- Tap "Add Review" and verify full review interface opens
- Add a review and rating, save it
- Check that it appears in the Home feed

### 2. Test Database Operations
- Try reviewing the same song multiple times
- Verify it updates the existing review instead of creating duplicates
- Test with different rating values (1-5)
- Test with review text, rating only, and both combined

### 3. Test Feed Display
- Create reviews for different songs
- Verify they appear in the Following Activity feed on Home tab
- Check that reviews show proper user profiles and song data

## Key Technical Improvements

1. **Eliminated Duplicate Database Entries**: The unique constraint prevents duplicate favorites/reviews
2. **Proper Upsert Operations**: Reviews now correctly update existing entries instead of creating new ones
3. **Complete Review Functionality**: Users can now review songs from all "recently played" locations
4. **Better Database Performance**: Added indexes for faster feed queries
5. **Consistent User Experience**: Review functionality works the same way everywhere

## Files Modified

- `Snare/Views/DiscoverView.swift` - Added review functionality
- `database_setup.sql` - Updated schema with missing columns and constraints  
- `migration_fix_user_favorites.sql` - New migration file for existing databases

## Next Steps

1. **Run the migration script** in your Supabase SQL Editor
2. Test the review functionality end-to-end
3. Monitor for any remaining issues

The review system should now work properly - users can review songs from recently played sections, reviews get stored correctly in the database without duplicates, and they appear properly in the feed!