import Foundation

/// Handles Apple Music specific deduplication logic
/// 
/// Apple Music's API doesn't include played-at timestamps, so we can't do simple
/// timestamp-based incremental sync like Spotify. Instead, we use a heuristic approach
/// that remembers the last song we processed and filters out everything we've seen before.
@MainActor
final class AppleMusicDeduplicationService {
    static let shared = AppleMusicDeduplicationService()
    
    // MARK: - UserDefaults Keys
    private let lastSeenAppleMusicSongIDsKey = "lastSeenAppleMusicSongIDs"
    private let lastSeenAppleMusicSongKey = "lastSeenAppleMusicSong"
    
    // MARK: - Data Structures
    struct LastSeenSong: Codable {
        let songId: String
    }
    
    private init() {}
    
    // MARK: - Public Interface
    
    /// Filters a list of Apple Music songs to only include new ones we haven't processed
    /// - Parameters:
    ///   - songs: Recently played songs from Apple Music API
    ///   - userId: Current user ID for cold-start safety checks
    /// - Returns: Array of songs that should be processed/stored
    func filterNewSongs(_ songs: [Song], userId: UUID) async -> [Song] {
        guard !songs.isEmpty else { return [] }
        
        print("🎵 AppleMusicDedup: Filtering \(songs.count) candidate songs")
        
        // Cold-start safety: if the DB has 0 history for this user, ignore any stale lastSeenId
        do {
            let totalCount = try await SupabaseService.shared.getListeningHistoryCount(userId: userId)
            if totalCount == 0 {
                print("🎵 AppleMusicDedup: Cold start detected - processing all songs")
                clearLastSeenSong()
                return Array(songs.prefix(30)) // Cap to 30 for first sync
            }
        } catch {
            print("🎵 AppleMusicDedup: Could not check history count, proceeding with normal filtering")
        }
        
        // Get the last song we processed
        guard let lastSeen = getLastSeenSong()?.songId else {
            print("🎵 AppleMusicDedup: No lastSeenId found, processing all songs")
            return Array(songs.prefix(30))
        }
        
        // Find the index of the last seen song
        if let lastSeenIndex = songs.firstIndex(where: { song in
            let currentId = song.appleMusicId ?? song.id.uuidString
            return currentId == lastSeen
        }) {
            // Only process songs that appear BEFORE the last seen one (those are newer)
            let newSongs = Array(songs.prefix(lastSeenIndex))
            print("🎵 AppleMusicDedup: Found lastSeenId at index \(lastSeenIndex), processing \(newSongs.count) new songs")
            return Array(newSongs.prefix(30)) // Cap to 30
        } else {
            // Last seen song not found - either first run or list changed significantly
            print("🎵 AppleMusicDedup: LastSeenId not found in current list, processing all songs")
            return Array(songs.prefix(30))
        }
    }
    
    /// Marks songs as processed by updating the last seen song ID
    /// - Parameter songs: Songs that were successfully processed
    func markSongsAsProcessed(_ songs: [Song]) {
        guard let firstSong = songs.first else { return }
        
        let newLastSeenId = firstSong.appleMusicId ?? firstSong.id.uuidString
        setLastSeenSong(newLastSeenId)
        print("🎵 AppleMusicDedup: Updated lastSeenId to \(newLastSeenId)")
    }
    
    /// Clears all deduplication state - useful for debugging or user reset
    func reset() {
        UserDefaults.standard.removeObject(forKey: "apple_music_last_seen_id")
        UserDefaults.standard.removeObject(forKey: "apple_music_last_sync_timestamp")
        clearLastSeenSong()
        print("🎵 AppleMusicDedup: Reset all deduplication state")
    }
    
    // MARK: - Private Helpers
    
    private func getLastSeenSong() -> LastSeenSong? {
        guard let data = UserDefaults.standard.data(forKey: lastSeenAppleMusicSongKey),
              let lastSeen = try? JSONDecoder().decode(LastSeenSong.self, from: data) else {
            return nil
        }
        return lastSeen
    }
    
    private func setLastSeenSong(_ songId: String) {
        let lastSeen = LastSeenSong(songId: songId)
        if let data = try? JSONEncoder().encode(lastSeen) {
            UserDefaults.standard.set(data, forKey: lastSeenAppleMusicSongKey)
        }
    }
    
    private func clearLastSeenSong() {
        UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongKey)
        UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongIDsKey)
    }
}
