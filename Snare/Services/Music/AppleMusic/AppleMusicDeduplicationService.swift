import Foundation

@MainActor
final class AppleMusicDeduplicationService {
    static let shared = AppleMusicDeduplicationService()
    
    private let lastSeenAppleMusicSongIDsKey = "lastSeenAppleMusicSongIDs"
    private let lastSeenAppleMusicSongKey = "lastSeenAppleMusicSong"
    
    struct LastSeenSong: Codable {
        let songId: String
    }
    
    private init() {}

    func filterNewSongs(_ songs: [Song], userId: UUID) async -> [Song] {
        guard !songs.isEmpty else { return [] }
        
        print("🎵 AppleMusicDedup: Filtering \(songs.count) candidate songs")
        
        do {
            let totalCount = try await SupabaseService.shared.getListeningHistoryCount(userId: userId)
            if totalCount == 0 {
                print("🎵 AppleMusicDedup: Cold start detected - processing all songs")
                clearLastSeenSong()
                return Array(songs.prefix(30)) 
            }
        } catch {
            print("🎵 AppleMusicDedup: Could not check history count, proceeding with normal filtering")
        }

         guard let lastSeen = await getLastSeenSongId(for: userId) else{
            print("🎵 AppleMusicDedup: No lastSeenId found (local/server), processing all songs")
            return Array(songs.prefix(30))        
        }

        if let top = songs.first {
            let topId = top.appleMusicId ?? top.id.uuidString
            if topId == lastSeen {
                print("🎵 AppleMusicDedup: Top id matches lastSeen (\(lastSeen)). No new songs.")
                return []
            }
        }
    
    
        if let lastSeenIndex = songs.firstIndex(where: { song in
            let currentId = song.appleMusicId ?? song.id.uuidString
            return currentId == lastSeen
        }) {
            let newSongs = Array(songs.prefix(lastSeenIndex))
            print("🎵 AppleMusicDedup: Found lastSeenId at index \(lastSeenIndex), processing \(newSongs.count) new songs")
            return Array(newSongs.prefix(30)) // Cap to 30
        } else {
            print("🎵 AppleMusicDedup: LastSeenId not found in current list, processing all songs")
            return Array(songs.prefix(30))
        }
    }

    func markSongsAsProcessed(_ songs: [Song]) {
        guard let firstSong = songs.first else { return }
        
        let newLastSeenId = firstSong.appleMusicId ?? firstSong.id.uuidString
        setLastSeenSong(newLastSeenId)
        print("🎵 AppleMusicDedup: Updated lastSeenId to \(newLastSeenId)")
    }
    
    func reset() {
        UserDefaults.standard.removeObject(forKey: "apple_music_last_seen_id")
        UserDefaults.standard.removeObject(forKey: "apple_music_last_sync_timestamp")
        clearLastSeenSong()
        print("🎵 AppleMusicDedup: Reset all deduplication state")
    }
    
    private func getLastSeenSongId(for userId: UUID) async -> String? {
        // Prefer local cursor stored in UserDefaults first
        if let data = UserDefaults.standard.data(forKey: lastSeenAppleMusicSongKey) {
            if let last = try? JSONDecoder().decode(LastSeenSong.self, from: data), !last.songId.isEmpty {
                print("🎵 AppleMusicDedup: Using local lastSeen from UserDefaults (json) -> \(last.songId)")
                return last.songId
            }
        }
        if let legacy = UserDefaults.standard.string(forKey: "apple_music_last_seen_id"), !legacy.isEmpty {
            print("🎵 AppleMusicDedup: Using local lastSeen from UserDefaults (legacy) -> \(legacy)")
            return legacy
        }

        // Fallback to server last listened only when local cursor is absent
        if let song = await ListeningHistoryService.shared.fetchLastListenedSong(for: userId.uuidString) {
            let serverId = song.appleMusicId ?? song.id.uuidString
            print("🎵 AppleMusicDedup: Using server fallback lastSeen -> \(serverId)")
            return serverId
        }
        return nil
    }
    
    private func clearLastSeenSong() {
        UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongKey)
        UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongIDsKey)
    }

    private func setLastSeenSong(_ songId: String) {
        // Store a compact representation for quick reads/debugging
        let last = LastSeenSong(songId: songId)
        if let data = try? JSONEncoder().encode(last) {
            UserDefaults.standard.set(data, forKey: lastSeenAppleMusicSongKey)
        }
        
        // Maintain a short history of IDs (most-recent first) for diagnostics
        var recentIds = UserDefaults.standard.stringArray(forKey: lastSeenAppleMusicSongIDsKey) ?? []
        if recentIds.first != songId {
            recentIds.removeAll(where: { $0 == songId })
            recentIds.insert(songId, at: 0)
            if recentIds.count > 50 { recentIds = Array(recentIds.prefix(50)) }
            UserDefaults.standard.set(recentIds, forKey: lastSeenAppleMusicSongIDsKey)
        }
        
        // Backward-compat: also set legacy key used elsewhere in the app
        UserDefaults.standard.set(songId, forKey: "apple_music_last_seen_id")
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "apple_music_last_sync_timestamp")
    }
}
