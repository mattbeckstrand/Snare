-- Fix playlist privacy settings for Apple Music library playlists
-- Since users explicitly chose to add these playlists to their profile, they should be accessible

-- Update Apple Music library playlists (owned by "You") to be public
UPDATE user_playlists 
SET is_public = true 
WHERE platform = 'apple_music' 
  AND playlist_owner = 'You' 
  AND is_public = false;

-- Also update any playlists that are marked as private but have "You" as owner
UPDATE user_playlists 
SET is_public = true 
WHERE playlist_owner = 'You' 
  AND is_public = false;

-- Show the updated playlists
SELECT 
    playlist_name,
    playlist_owner,
    platform,
    is_public,
    created_at
FROM user_playlists 
WHERE playlist_owner = 'You'
ORDER BY created_at DESC; 