import SwiftUI
import Foundation
import Combine

@MainActor
class MusicServiceManager: ObservableObject {
    static let shared = MusicServiceManager()
    
    enum MusicPlatform: String, CaseIterable {
        case spotify = "Spotify"
        case appleMusic = "Apple Music"
    }
    
    @Published var isLoading: Bool = false
    @Published var error: String?

    // Playback state
    @Published var currentSong: Song? = nil
    @Published var isPlaying: Bool = false
    
    let spotifyService = SpotifyService.shared
    let appleMusicService = AppleMusicService.shared
    private let musicService = MusicService.shared
    private lazy var syncManager = SyncManager.shared
    private let loadingStateManager = LoadingStateManager.shared

    // Keep Combine cancellables for observing other view models
    private var cancellables = Set<AnyCancellable>()

    private init() {
        // Forward authorization changes from MusicPlatformAuthViewModel so any
        // view observing MusicServiceManager will refresh when the user
        // connects / disconnects a platform (e.g. Apple Music).
        let platformAuth = MusicPlatformAuthViewModel.shared

        platformAuth.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }
    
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
        }
        
        // Fallback to platform APIs
        let results = await withTaskGroup(of: [Song].self) { group in
            var allSongs: [Song] = []
            
            if isPlatformConnected(.spotify) {
                group.addTask {
                    do {
                        return try await self.spotifyService.getRecentlyPlayed(limit: limit/2)
                    } catch {
                        return []
                    }
                }
            }
            
            if isPlatformConnected(.appleMusic) {
                group.addTask {
                    do {
                        return try await self.appleMusicService.getRecentlyPlayed(limit: limit/2)
                    } catch {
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
        let platforms = MusicPlatform.allCases.filter { isPlatformConnected($0) }
        return platforms
    }
    
    var hasAnyConnection: Bool {
        let result = !connectedPlatforms.isEmpty
        return result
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
    
    /// Play a song on any connected platform. If the song's native platform isn't connected, we try to find the same track on another connected platform (by ISRC first, then title+artist search).
    func playSong(_ song: Song) async throws {
         // If the requested song is already playing, toggle pause
        if let current = currentSong, current.id == song.id, isPlaying {
            try await pausePlayback()
            return
        }
        // 1. Try native playback first
        if let _ = song.spotifyId, isPlatformConnected(.spotify) {
            do {
                try await spotifyService.playSong(song)
                currentSong = song
                isPlaying = true
                return
            } catch {
                // Fall through to fallback logic
            }
        }
        if let _ = song.appleMusicId, isPlatformConnected(.appleMusic) {
            do {
                try await appleMusicService.playSong(song)
                currentSong = song
                isPlaying = true
                return
            } catch {
                // Fall through to fallback logic
            }
        }

        // 2. Fallback: search on other connected platforms
        let searchQuery: String = {
            if let isrc = song.isrc, !isrc.isEmpty { return isrc }
            return "\(song.title) \(song.artist)"
        }()

        // Attempt Apple Music if connected
        if isPlatformConnected(.appleMusic) {
            do {
                let matches = try await appleMusicService.searchSongs(query: searchQuery, limit: 1)
                if let match = matches.first {
                    try await appleMusicService.playSong(match)
                    currentSong = match
                    isPlaying = true
                    return
                }
            } catch { }
        }

        // Attempt Spotify if connected
        if isPlatformConnected(.spotify) {
            do {
                let matches = try await spotifyService.searchSongs(query: searchQuery, limit: 1)
                if let match = matches.first {
                    try await spotifyService.playSong(match)
                    currentSong = match
                    isPlaying = true
                    return
                }
            } catch { }
        }

        throw NSError(domain: "MusicServiceManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unable to play this track on connected platforms."])
    }

    func pausePlayback() async throws {
        if let current = currentSong {
            if let _ = current.spotifyId, isPlatformConnected(.spotify) {
                try? await spotifyService.pause()
            }
            if let _ = current.appleMusicId, isPlatformConnected(.appleMusic) {
                try? await appleMusicService.pause()
            }
        }
        isPlaying = false
    }
    
    // MARK: - Playlists
    
    /// Get user's playlists from all connected platforms
    /// - Returns: Array of playlists from all connected platforms
    func getUserPlaylists() async throws -> [Playlist] {
        print("🔗 MusicServiceManager: Starting getUserPlaylists")
        loadingStateManager.startLoading("playlists", message: "Loading playlists...")
        defer { loadingStateManager.stopLoading("playlists") }
        
        let results = await withTaskGroup(of: [Playlist].self) { group in
            var allPlaylists: [Playlist] = []
            
            if isPlatformConnected(.spotify) {
                print("🔗 MusicServiceManager: Spotify is connected, fetching playlists...")
                group.addTask {
                    do {
                        let spotifyPlaylists = try await self.spotifyService.getUserPlaylists()
                        print("🔗 MusicServiceManager: Successfully fetched \(spotifyPlaylists.count) Spotify playlists")
                        return spotifyPlaylists
                    } catch {
                        print("🔗 MusicServiceManager: Error fetching Spotify playlists: \(error)")
                        return []
                    }
                }
            } else {
                print("🔗 MusicServiceManager: Spotify is not connected")
            }
            
            if isPlatformConnected(.appleMusic) {
                print("🔗 MusicServiceManager: Apple Music is connected, fetching playlists...")
                group.addTask {
                    do {
                        let appleMusicPlaylists = try await self.appleMusicService.getUserPlaylists()
                        print("🔗 MusicServiceManager: Successfully fetched \(appleMusicPlaylists.count) Apple Music playlists")
                        return appleMusicPlaylists
                    } catch {
                        print("🔗 MusicServiceManager: Error fetching Apple Music playlists: \(error)")
                        return []
                    }
                }
            } else {
                print("🔗 MusicServiceManager: Apple Music is not connected")
            }
            
            for await playlists in group {
                allPlaylists.append(contentsOf: playlists)
            }
            
            print("🔗 MusicServiceManager: Total playlists fetched: \(allPlaylists.count)")
            return allPlaylists
        }
        
        return results
    }
    
    /// Get playlists from a specific platform
    /// - Parameter platform: The platform to get playlists from
    /// - Returns: Array of playlists from the specified platform
    func getUserPlaylists(from platform: MusicPlatform) async throws -> [Playlist] {
        guard self.isPlatformConnected(platform) else {
            throw NSError(domain: "MusicServiceManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(platform.rawValue) is not connected"])
        }
        
        switch platform {
        case .spotify:
            return try await spotifyService.getUserPlaylists()
        case .appleMusic:
            return try await appleMusicService.getUserPlaylists()
        }
    }
    
    /// Get tracks from a specific playlist
    /// - Parameter playlist: The playlist to get tracks from
    /// - Returns: Array of songs in the playlist
    func getPlaylistTracks(_ playlist: Playlist) async throws -> [Song] {
        do {
            switch playlist.platform {
            case "spotify":
                return try await spotifyService.getPlaylistTracks(playlistId: playlist.platformId)
            case "apple_music":
                return try await appleMusicService.getPlaylistTracks(playlistId: playlist.platformId)
            default:
                throw NSError(domain: "MusicServiceManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unsupported platform: \(playlist.platform)"])
            }
        } catch {
            // Provide more specific error messages
            let errorMessage: String
            switch playlist.platform {
            case "apple_music":
                errorMessage = "Unable to load Apple Music playlist. It may be private or no longer available."
            case "spotify":
                errorMessage = "Unable to load Spotify playlist. It may be private or no longer available."
            default:
                errorMessage = "Unable to load playlist from \(playlist.platform)."
            }
            throw NSError(domain: "MusicServiceManager", code: 4, userInfo: [NSLocalizedDescriptionKey: errorMessage])
        }
    }
    
    /// Get tracks from a public playlist without requiring user authentication
    /// - Parameter playlist: The playlist to get tracks from
    /// - Returns: Array of songs in the playlist
    func getPublicPlaylistTracks(_ playlist: Playlist) async throws -> [Song] {
        // Allow access to public playlists or playlists owned by the current user
        let isCurrentUserPlaylist = playlist.owner == "You"
        
        // For Apple Music, personal playlists are often private but may still be accessible
        // through the catalog API. Only block access for explicitly private playlists
        // that are not owned by the current user.
        if playlist.platform == "apple_music" {
            // For Apple Music, try to access even if marked as private
            // The API will return an error if truly inaccessible
        } else if !playlist.isPublic && !isCurrentUserPlaylist {
            // For other platforms, block access to private playlists
            throw NSError(domain: "MusicServiceManager", code: 5, userInfo: [NSLocalizedDescriptionKey: "This playlist is private and cannot be accessed."])
        }
        
        do {
            switch playlist.platform {
            case "spotify":
                return try await spotifyService.getPublicPlaylistTracks(playlistId: playlist.platformId)
            case "apple_music":
                return try await appleMusicService.getPublicPlaylistTracks(playlistId: playlist.platformId)
            default:
                throw NSError(domain: "MusicServiceManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unsupported platform: \(playlist.platform)"])
            }
        } catch {
            // If public access fails and this is the current user's playlist, try authenticated access
            if isCurrentUserPlaylist {
                do {
                    return try await getPlaylistTracks(playlist)
                } catch {
                    // If both methods fail, throw the original error
                    throw error
                }
            }
            
            // Provide more specific error messages
            let errorMessage: String
            switch playlist.platform {
            case "apple_music":
                errorMessage = "Unable to load Apple Music playlist. It may be private or no longer available."
            case "spotify":
                errorMessage = "Unable to load Spotify playlist. It may be private or no longer available."
            default:
                errorMessage = "Unable to load playlist from \(playlist.platform)."
            }
            throw NSError(domain: "MusicServiceManager", code: 4, userInfo: [NSLocalizedDescriptionKey: errorMessage])
        }
    }
    
    /// Adds a playlist to the user's library on a specified platform.
    /// - Parameters:
    ///   - playlist: The playlist to add.
    ///   - platform: The platform to add the playlist to ("spotify" or "apple_music").
    func addPlaylistToLibrary(_ playlist: Playlist, to platform: String) async throws {
        // Find the tracks for the given playlist first
        let tracks = try await getPublicPlaylistTracks(playlist)
        
        guard !tracks.isEmpty else {
            throw NSError(domain: "MusicServiceManager", code: 6, userInfo: [NSLocalizedDescriptionKey: "Cannot add an empty playlist."])
        }
        
        // Use the appropriate service to create the playlist and add tracks
        switch platform {
        case "spotify":
            guard isPlatformConnected(.spotify) else {
                throw NSError(domain: "MusicServiceManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Spotify is not connected."])
            }
            try await spotifyService.addPlaylistToLibrary(name: playlist.name, description: playlist.description, tracks: tracks)
            
        case "apple_music":
            guard isPlatformConnected(.appleMusic) else {
                throw NSError(domain: "MusicServiceManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Apple Music is not connected."])
            }
            try await appleMusicService.addPlaylistToLibrary(name: playlist.name, description: playlist.description, tracks: tracks)
            
        default:
            throw NSError(domain: "MusicServiceManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unsupported platform: \(platform)"])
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
