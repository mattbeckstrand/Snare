# ISRC Implementation Guide

## Overview
This guide documents the implementation of ISRC (International Standard Recording Code) based song uniqueness in the Snare music platform.

## Database Changes Required

### 1. Add ISRC Column to Songs Table
Run this SQL command in your Supabase SQL editor:

```sql
ALTER TABLE songs
ADD COLUMN isrc TEXT UNIQUE;
```

The `UNIQUE` constraint ensures no duplicate ISRCs can be inserted.

## Code Changes Made

### 1. Song Model (`Snare/Models/Song.swift`)
- Added `isrc: String?` property
- Updated `CodingKeys` to include `isrc`
- Updated initializer to accept `isrc` parameter
- Made `Profile` struct conform to `Equatable` for caching

### 2. MusicService (`Snare/Services/MusicService.swift`)
- Added `isrc` field to `SongMetadata` struct
- Updated `storeSong()` to prioritize ISRC checking:
  1. First check: ISRC uniqueness
  2. Second check: Platform IDs (Spotify, Apple Music)
  3. Final fallback: Title/Artist match
- Updated `verifySongExists()` to check ISRC first
- Added `findSongByISRC()` helper function

### 3. SpotifyService (`Snare/Services/SpotifyService.swift`)
- Updated `convertToAppSong()` to extract ISRC from `track.external_ids["isrc"]`
- Added ISRC parameter to Song creation

### 4. SpotifyTrackObject (`Snare/Services/ListeningHistoryService.swift`)
- Added `external_ids: [String: String]?` property
- Updated `CodingKeys` to include `external_ids`

### 5. AppleMusicService (`Snare/Services/AppleMusicService.swift`)
- Updated `convertToAppSong()` to include `isrc: nil` (Apple Music doesn't provide ISRC through MusicKit)
- Updated all Song creation calls to include ISRC parameter

### 6. CacheService (`Snare/Services/CacheService.swift`)
- Created new caching service for profile data
- Added `save()`, `load()`, and `remove()` methods

### 7. ProfileViewModel (`Snare/ViewModels/ProfileViewModel.swift`)
- Integrated caching to prevent UI flicker on refresh
- Updated fetch methods to load from cache first, then network
- Modified `forceRefreshAll()` to clear cache and refetch

## How It Works

### Song Uniqueness Priority
1. **ISRC** (highest priority): If available, prevents true duplicates
2. **Platform IDs**: Spotify ID or Apple Music ID
3. **Title/Artist**: Fallback for songs without platform IDs

### Data Flow
1. Songs are fetched from Spotify/Apple Music APIs
2. ISRC is extracted (Spotify) or set to nil (Apple Music)
3. `storeSong()` checks for existing songs in priority order
4. If no duplicates found, new song is created
5. If duplicate found, existing song is updated with missing platform IDs/ISRC

### Caching System
- Profile data is cached locally using UserDefaults
- Cache is loaded immediately for instant UI display
- Network data is fetched in background and compared with cache
- UI only updates if data actually changed

## Benefits

1. **Eliminates True Duplicates**: ISRC ensures the same recording isn't stored multiple times
2. **Cross-Platform Compatibility**: Same song from different platforms is recognized as identical
3. **Improved Performance**: Caching reduces network requests and UI flicker
4. **Data Integrity**: Database-level UNIQUE constraint prevents duplicates
5. **Backward Compatibility**: Existing songs without ISRC continue to work

## Testing

After implementation:
1. Clear your songs table: `DELETE FROM songs;`
2. Clear listening history: `DELETE FROM listening_history;`
3. Test adding songs from both Spotify and Apple Music
4. Verify no duplicates are created for the same song
5. Test profile page refresh - should be smooth without flicker

## Notes

- Spotify provides ISRC through the `external_ids` field
- Apple Music doesn't provide ISRC through MusicKit (limitation of the API)
- The system gracefully handles songs without ISRC
- Cache is automatically invalidated on force refresh
- All existing code continues to work unchanged 