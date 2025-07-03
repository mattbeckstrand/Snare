import SwiftUI
import Foundation

@MainActor 
class SyncManager: ObservableObject {
    static let shared = SyncManager()
    
    @Published var isSyncing: Bool = false
    @Published var lastSyncDate: Date?
    @Published var syncStatus: String = ""
    
    private let spotifyService = SpotifyService.shared
    private let appleMusicService = AppleMusicService.shared
    private let musicService = MusicService.shared
    private let loadingStateManager = LoadingStateManager.shared
    
    // Track last sync to avoid too frequent syncs
    private let minSyncInterval: TimeInterval = 60 // 1 minute minimum between syncs
    
    private init() {
        // Load last sync date from UserDefaults
        if let lastSync = UserDefaults.standard.object(forKey: "last_sync_date") as? Date {
            self.lastSyncDate = lastSync
        }
    }
    
    func sync() async {
        // Prevent concurrent syncs
        guard !isSyncing else { 
            print("🔄 [SyncManager] Sync already in progress, skipping")
            return 
        }
        
        // Check minimum interval
        if let lastSync = lastSyncDate,
           Date().timeIntervalSince(lastSync) < minSyncInterval {
            print("🔄 [SyncManager] Too soon since last sync, skipping")
            return
        }
        
        print("🔄 [SyncManager] Starting sync process")
        isSyncing = true
        loadingStateManager.startMusicSync()
        
        // 🔒 Safety watchdog – prevent indefinite syncs (network stalls, etc.)
        Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: 60 * 1_000_000_000) // 60-second guard
            await MainActor.run {
                if let self = self, self.isSyncing {
                    print("⚠️ [SyncManager] sync exceeded 60 s – forcing completion to unblock UI")
                    self.isSyncing = false
                    self.loadingStateManager.stopMusicSync()
                }
            }
        }
        
        defer {
            isSyncing = false
            loadingStateManager.stopMusicSync()
            lastSyncDate = Date()
            UserDefaults.standard.set(lastSyncDate, forKey: "last_sync_date")
        }
        
        var totalNewSongs = 0
        
        // Sync Spotify first (usually faster)
        do {
            syncStatus = "Syncing Spotify..."
            let spotifyCount = await syncSpotify()
            totalNewSongs += spotifyCount
            print("🎵 [SyncManager] Spotify sync completed: \(spotifyCount) new songs")
        } catch {
            print("❌ [SyncManager] Spotify sync failed: \(error.localizedDescription)")
        }
        
        // Then sync Apple Music
        do {
            syncStatus = "Syncing Apple Music..."
            let appleMusicCount = await syncAppleMusic()
            totalNewSongs += appleMusicCount
            print("🍎 [SyncManager] Apple Music sync completed: \(appleMusicCount) new songs")
        } catch {
            print("❌ [SyncManager] Apple Music sync failed: \(error.localizedDescription)")
        }
        
        syncStatus = totalNewSongs > 0 ? "Synced \(totalNewSongs) new songs" : "Already up to date"
        print("✅ [SyncManager] Sync completed: \(totalNewSongs) total new songs")
    }
    
    private func syncSpotify() async -> Int {
        // Check if Spotify is connected
        guard let connection = try? await SpotifyAuthService.shared.getTokens(),
              connection.isActive else {
            print("🎵 [SyncManager] Spotify not connected, skipping")
            return 0
        }
        
        do {
            // Get recent plays from Spotify (simplified - no complex deduplication)
            let recentPlays = try await spotifyService.getRecentlyPlayed(limit: 50)
            
            // Filter out songs we've already seen (simple timestamp check)
            let lastSpotifySync = UserDefaults.standard.object(forKey: "last_spotify_sync") as? Date
            let newSongs = recentPlays.filter { song in
                guard let playedAt = song.playedAt else { return false }
                return lastSpotifySync == nil || playedAt > lastSpotifySync!
            }
            
            // Store new songs
            var storedCount = 0
            for song in newSongs {
                do {
                    try await musicService.storeSong(song)
                    storedCount += 1
                } catch {
                    // Continue with other songs if one fails
                    print("⚠️ [SyncManager] Failed to store Spotify song: \(song.title)")
                    continue
                }
            }
            
            // Update last sync timestamp
            if let mostRecent = recentPlays.first?.playedAt {
                UserDefaults.standard.set(mostRecent, forKey: "last_spotify_sync")
            }
            
            return storedCount
            
        } catch {
            print("❌ [SyncManager] Spotify sync error: \(error.localizedDescription)")
            return 0
        }
    }
    
    private func syncAppleMusic() async -> Int {
        // Check if Apple Music is authorized
        guard await AppleMusicAuthService.shared.isAuthorized() else {
            print("🍎 [SyncManager] Apple Music not authorized, skipping")
            return 0
        }
        
        do {
            // Get recent plays from Apple Music
            let recentPlays = try await appleMusicService.getRecentlyPlayed(limit: 50)
            
            // Simple deduplication using Apple Music ID
            let lastAppleMusicSync = UserDefaults.standard.object(forKey: "last_apple_music_sync") as? Date
            let newSongs = recentPlays.filter { song in
                guard let playedAt = song.playedAt else { return false }
                return lastAppleMusicSync == nil || playedAt > lastAppleMusicSync!
            }
            
            // Store new songs
            var storedCount = 0
            for song in newSongs {
                do {
                    try await musicService.storeSong(song)
                    storedCount += 1
                } catch {
                    // Continue with other songs if one fails
                    print("⚠️ [SyncManager] Failed to store Apple Music song: \(song.title)")
                    continue
                }
            }
            
            // Update last sync timestamp
            if let mostRecent = recentPlays.first?.playedAt {
                UserDefaults.standard.set(mostRecent, forKey: "last_apple_music_sync")
            }
            
            return storedCount
            
        } catch {
            print("❌ [SyncManager] Apple Music sync error: \(error.localizedDescription)")
            return 0
        }
    }
    
    // Quick sync for initial load (lighter weight)
    func quickSync() async {
        guard !isSyncing else { return }
        
        print("⚡ [SyncManager] Starting quick sync")
        isSyncing = true
        loadingStateManager.startLoading("quick_sync", message: "Updating...")
        
        // 🔒 Safety watchdog – ensure we never leave `isSyncing` stuck to true in case
        // any network call below hangs longer than expected (e.g. poor connectivity).
        Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: 20 * 1_000_000_000) // 20 s timeout
            await MainActor.run {
                if let self = self, self.isSyncing {
                    print("⚠️ [SyncManager] quickSync exceeded 20 s – forcing completion to unblock UI")
                    self.isSyncing = false
                    self.loadingStateManager.stopLoading("quick_sync")
                }
            }
        }
        
        defer {
            isSyncing = false
            loadingStateManager.stopLoading("quick_sync")
        }
        
        // Only sync last 10 items from each platform
        do {
            if let _ = try? await SpotifyAuthService.shared.getTokens() {
                let recentPlays = try await spotifyService.getRecentlyPlayed(limit: 10)
                for song in recentPlays.prefix(5) { // Only top 5
                    try? await musicService.storeSong(song)
                }
            }
        } catch {
            print("⚡ [SyncManager] Quick Spotify sync failed: \(error.localizedDescription)")
        }
        
        do {
            if await AppleMusicAuthService.shared.isAuthorized() {
                let recentPlays = try await appleMusicService.getRecentlyPlayed(limit: 10)
                for song in recentPlays.prefix(5) { // Only top 5
                    try? await musicService.storeSong(song)
                }
            }
        } catch {
            print("⚡ [SyncManager] Quick Apple Music sync failed: \(error.localizedDescription)")
        }
        
        print("⚡ [SyncManager] Quick sync completed")
    }
    
    // Reset sync state (useful for debugging)
    func resetSyncState() {
        UserDefaults.standard.removeObject(forKey: "last_spotify_sync")
        UserDefaults.standard.removeObject(forKey: "last_apple_music_sync")
        UserDefaults.standard.removeObject(forKey: "last_sync_date")
        lastSyncDate = nil
        print("🔄 [SyncManager] Sync state reset")
    }
    
    // Check if sync is needed
    var needsSync: Bool {
        guard let lastSync = lastSyncDate else { return true }
        return Date().timeIntervalSince(lastSync) > 300 // 5 minutes
    }
}