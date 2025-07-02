import SwiftUI
import Foundation

@MainActor
class MusicServiceManager: ObservableObject {
    static let shared = MusicServiceManager()
    
    enum MusicPlatform: String, CaseIterable {
        case spotify = "Spotify"
        case appleMusic = "Apple Music"
    }
    
    @Published var isLoading: Bool = false
    @Published var error: String?
    
    private let spotifyService = SpotifyService.shared
    private let appleMusicService = AppleMusicService.shared
    private let musicService = MusicService.shared
    private let syncManager = SyncManager.shared
    private let loadingStateManager = LoadingStateManager.shared
    
    private init() {}
    
    // MARK: - Unified Search
    
    func search(query: String, platforms: [MusicPlatform] = MusicPlatform.allCases) async throws -> [Song] {
        guard !query.isEmpty else { return [] }
        
        loadingStateManager.startLoading("search", message: "Searching...")
        defer { loadingStateManager.stopLoading("search") }
        
        // Run searches in parallel for connected platforms
        let results = await withTaskGroup(of: [Song].self) { group in
            var allSongs: [Song] = []
            
            for platform in platforms where self.isPlatformConnected(platform) {
                group.addTask {
                    do {
                        switch platform {
                        case .spotify:
                            return try await self.spotifyService.searchSongs(query: query, limit: 25)
                        case .appleMusic:
                            return try await self.appleMusicService.searchSongs(query: query, limit: 25)
                        }
                    } catch {
                        print("⚠️ [MusicServiceManager] \(platform.rawValue) search failed: \(error.localizedDescription)")
                        return []
                    }
                }
            }
            
            for await songs in group {
                allSongs.append(contentsOf: songs)
            }
            
            return allSongs
        }
        
        // Simple deduplication by title and artist
        return deduplicateSongs(results)
    }
    
    // MARK: - Unified Recently Played
    
    func getRecentlyPlayed(limit: Int = 50) async throws -> [Song] {
        loadingStateManager.startLoading("recent", message: "Loading recent music...")
        defer { loadingStateManager.stopLoading("recent") }
        
        // Try database first (fastest)
        do {
            let dbSongs = try await musicService.getRecentSongs(limit: limit)
            if !dbSongs.isEmpty {
                return dbSongs
            }
        } catch {
            print("⚠️ [MusicServiceManager] Database fetch failed, trying platforms directly")
        }
        
        // Fallback to platform APIs
        let results = await withTaskGroup(of: [Song].self) { group in
            var allSongs: [Song] = []
            
            if isPlatformConnected(.spotify) {
                group.addTask {
                    do {
                        return try await self.spotifyService.getRecentlyPlayed(limit: limit/2)
                    } catch {
                        print("⚠️ [MusicServiceManager] Spotify recent failed: \(error.localizedDescription)")
                        return []
                    }
                }
            }
            
            if isPlatformConnected(.appleMusic) {
                group.addTask {
                    do {
                        return try await self.appleMusicService.getRecentlyPlayed(limit: limit/2)
                    } catch {
                        print("⚠️ [MusicServiceManager] Apple Music recent failed: \(error.localizedDescription)")
                        return []
                    }
                }
            }
            
            for await songs in group {
                allSongs.append(contentsOf: songs)
            }
            
            return allSongs
        }
        
        // Sort by play date and return requested limit
        let sortedSongs = results
            .sorted { (song1, song2) in
                let date1 = song1.playedAt ?? Date.distantPast
                let date2 = song2.playedAt ?? Date.distantPast
                return date1 > date2
            }
            .prefix(limit)
        
        return Array(sortedSongs)
    }
    
    // MARK: - Unified Sync
    
    func syncAllPlatforms() async {
        await syncManager.sync()
    }
    
    func quickSync() async {
        await syncManager.quickSync()
    }
    
    var isSyncing: Bool {
        syncManager.isSyncing
    }
    
    var lastSyncDate: Date? {
        syncManager.lastSyncDate
    }
    
    var needsSync: Bool {
        syncManager.needsSync
    }
    
    // MARK: - Platform Status
    
    var connectedPlatforms: [MusicPlatform] {
        MusicPlatform.allCases.filter { isPlatformConnected($0) }
    }
    
    var hasAnyConnection: Bool {
        !connectedPlatforms.isEmpty
    }
    
    func platformStatus() -> String {
        let connected = connectedPlatforms.map { $0.rawValue }
        if connected.isEmpty {
            return "No platforms connected"
        } else {
            return "Connected: \(connected.joined(separator: ", "))"
        }
    }
    
    // MARK: - Error Handling
    
    func clearError() {
        error = nil
        loadingStateManager.clearError()
    }
    
    // MARK: - Private Helpers
    
    private func deduplicateSongs(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        var result: [Song] = []
        
        for song in songs {
            // Create a simple key from title and artist (normalized)
            let key = "\(song.title.lowercased())|\(song.artist.lowercased())"
            
            if !seen.contains(key) {
                seen.insert(key)
                result.append(song)
            }
        }
        
        return result
    }
    
    // MARK: - Convenience Methods
    
    // Get songs for a specific platform
    func getRecentlyPlayed(from platform: MusicPlatform, limit: Int = 50) async throws -> [Song] {
        guard self.isPlatformConnected(platform) else {
            throw NSError(domain: "MusicServiceManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(platform.rawValue) is not connected"])
        }
        
        switch platform {
        case .spotify:
            return try await spotifyService.getRecentlyPlayed(limit: limit)
        case .appleMusic:
            return try await appleMusicService.getRecentlyPlayed(limit: limit)
        }
    }
    
    // Search on a specific platform
    func search(query: String, on platform: MusicPlatform, limit: Int = 25) async throws -> [Song] {
        guard self.isPlatformConnected(platform) else {
            throw NSError(domain: "MusicServiceManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(platform.rawValue) is not connected"])
        }
        
        switch platform {
        case .spotify:
            return try await spotifyService.searchSongs(query: query, limit: limit)
        case .appleMusic:
            return try await appleMusicService.searchSongs(query: query, limit: limit)
        }
    }
    
    // Store a song (unified interface)
    func storeSong(_ song: Song) async throws {
        try await musicService.storeSong(song)
    }
    
    // Play a song on its native platform
    func playSong(_ song: Song) async throws {
        if let _ = song.spotifyId, isPlatformConnected(.spotify) {
            try await spotifyService.playSong(song)
        } else if let _ = song.appleMusicId, isPlatformConnected(.appleMusic) {
            try await appleMusicService.playSong(song)
        } else {
            throw NSError(domain: "MusicServiceManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "No suitable platform found to play this song"])
        }
    }
    
    // Helper to check connection status on the MainActor
    private func isPlatformConnected(_ platform: MusicPlatform) -> Bool {
        switch platform {
        case .spotify:
            return MusicPlatformAuthViewModel.shared.isSpotifyAuthorized
        case .appleMusic:
            return MusicPlatformAuthViewModel.shared.isAppleMusicAuthorized
        }
    }
}
