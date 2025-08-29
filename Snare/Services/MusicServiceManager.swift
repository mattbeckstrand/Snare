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
    private let seenSongsService = SeenSongsService.shared
    private lazy var syncManager = SyncManager.shared
    
    // Make syncManager accessible for external use
    var syncManagerInstance: SyncManager {
        return syncManager
    }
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
        
        // If user has no connected platforms, perform a public search using Spotify
        if !hasAnyConnection {
            do {
                let songs = try await self.spotifyService.searchSongs(query: query, limit: 50)
                return deduplicateSongs(songs)
            } catch {
                // If the public search fails, return an empty array or handle the error
                return []
            }
        }
        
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
    
    func searchAlbums(query: String, platforms: [MusicPlatform] = MusicPlatform.allCases) async throws -> [Album] {
        guard !query.isEmpty else { return [] }

        if !hasAnyConnection {
            return try await spotifyService.searchAlbums(query: query, limit: 20)
        }

        let results = await withTaskGroup(of: [Album].self) { group in
            var allAlbums: [Album] = []
            for platform in platforms where self.isPlatformConnected(platform) {
                group.addTask {
                    do {
                        switch platform {
                        case .spotify:
                            return try await self.spotifyService.searchAlbums(query: query, limit: 10)
                        case .appleMusic:
                            return try await self.appleMusicService.searchAlbums(query: query, limit: 10)
                        }
                    } catch {
                        return []
                    }
                }
            }
            for await albums in group {
                allAlbums.append(contentsOf: albums)
            }
            return allAlbums
        }
        return results
    }

    func searchArtists(query: String, platforms: [MusicPlatform] = MusicPlatform.allCases) async throws -> [Artist] {
        guard !query.isEmpty else { return [] }

        if !hasAnyConnection {
            let spotifyArtists = try await spotifyService.searchArtists(query: query, limit: 20)
            return spotifyArtists.map { Artist(id: $0.id, name: $0.name, artworkURL: $0.images.first?.url, genres: nil) }
        }

        let results = await withTaskGroup(of: [Artist].self) { group in
            var allArtists: [Artist] = []
            for platform in platforms where self.isPlatformConnected(platform) {
                group.addTask {
                    do {
                        switch platform {
                        case .spotify:
                            let spotifyArtists = try await self.spotifyService.searchArtists(query: query, limit: 10)
                            return spotifyArtists.map { Artist(id: $0.id, name: $0.name, artworkURL: $0.images.first?.url, genres: nil) }
                        case .appleMusic:
                            return try await self.appleMusicService.searchArtists(query: query, limit: 10)
                        }
                    } catch {
                        return []
                    }
                }
            }
            for await artists in group {
                allArtists.append(contentsOf: artists)
            }
            return allArtists
        }
        return results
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
    
    /// Enhanced sync with better error handling and coordination - SIMPLIFIED to prevent crashes
    func enhancedQuickSync() async -> Bool {

        let startTime = Date()
        
        do {
            // Use the enhanced sync method from sync manager (simplified)
            let success = await syncManager.enhancedSync()
            
            let elapsed = Date().timeIntervalSince(startTime)
            if success {

            } else {

            }
            
            return success
        } catch {
            let elapsed = Date().timeIntervalSince(startTime)

            return false
        }
    }
    
    /// Original quickSync method for compatibility
    func quickSync() async {

        let startTime = Date()
        
        // Use the sync manager's public methods
        await syncManager.sync()
        
        let elapsed = Date().timeIntervalSince(startTime)

        
        // Post notification that sync is complete
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
        }
    }
    
    /// SIMPLIFIED: Quick sync without enhanced features to prevent crashes
    func quickSyncSimple() async {

        let startTime = Date()
        
        // Use the sync manager's public methods
        await syncManager.sync()
        
        let elapsed = Date().timeIntervalSince(startTime)

        
        // Post notification that sync is complete
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
        }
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
    
    /// Play a song on any connected platform. Enhanced with ISRC lookup via Spotify for better cross-platform matching.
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
                await seenSongsService.markSongAsSeen(songId: song.id, context: "reels")
                currentSong = song
                isPlaying = true
                return
            } catch {
    
            }
        }
        if let _ = song.appleMusicId, isPlatformConnected(.appleMusic) {
            do {
                try await appleMusicService.playSong(song)
                await seenSongsService.markSongAsSeen(songId: song.id, context: "reels")
                currentSong = song
                isPlaying = true
                return
            } catch {
    
            }
        }

        // 2. Enhanced fallback: try to get ISRC first, then use title+artist
        let isrcQuery = await findISRCViaSpotify(for: song)
        let titleArtistQuery = "\(song.title) \(song.artist)"
        
        // 3. Try Apple Music with both search strategies
        if isPlatformConnected(.appleMusic) {
            // Try ISRC first if we found one
            if let isrc = isrcQuery {
                do {
                    let matches = try await appleMusicService.searchSongs(query: isrc, limit: 1)
                    if let match = matches.first {
                        try await appleMusicService.playSong(match)
                        await seenSongsService.markSongAsSeen(songId: match.id, context: "reels")
                        currentSong = match
                        isPlaying = true
            
                        return
                    }
                } catch {
        
                }
            }
            
            // Fallback to title+artist search
            do {
                let matches = try await appleMusicService.searchSongs(query: titleArtistQuery, limit: 1)
                if let match = matches.first {
                    try await appleMusicService.playSong(match)
                    await seenSongsService.markSongAsSeen(songId: match.id, context: "reels")
                    currentSong = match
                    isPlaying = true
        
                    return
                }
            } catch {
    
            }
        }

        // 4. Try Spotify (avoid searching again if we already did)
        if isPlatformConnected(.spotify) && song.spotifyId == nil {
            do {
                let matches = try await spotifyService.searchSongs(query: titleArtistQuery, limit: 1)
                if let match = matches.first {
                    try await spotifyService.playSong(match)
                    await seenSongsService.markSongAsSeen(songId: match.id, context: "reels")
                    currentSong = match
                    isPlaying = true
        
                    return
                }
            } catch {
    
            }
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

    func resumePlayback() async throws {
        if let current = currentSong {
            if let _ = current.spotifyId, isPlatformConnected(.spotify) {
                try? await spotifyService.resume()
            }
            if let _ = current.appleMusicId, isPlatformConnected(.appleMusic) {
                try? await appleMusicService.resume()
            }
        }
        isPlaying = true
    }
    
    // MARK: - Playlists
    
    /// Get user's playlists from all connected platforms
    /// - Returns: Array of playlists from all connected platforms
    func getUserPlaylists() async throws -> [Playlist] {

        loadingStateManager.startLoading("playlists", message: "Loading playlists...")
        defer { loadingStateManager.stopLoading("playlists") }
        
        let results = await withTaskGroup(of: [Playlist].self) { group in
            var allPlaylists: [Playlist] = []
            
            if isPlatformConnected(.spotify) {
                group.addTask {
                    do {
                        let spotifyPlaylists = try await self.spotifyService.getUserPlaylists()
                        return spotifyPlaylists
                    } catch {
                        return []
                    }
                }
            }
            
            if isPlatformConnected(.appleMusic) {
                group.addTask {
                    do {
                        let appleMusicPlaylists = try await self.appleMusicService.getUserPlaylists()
                        return appleMusicPlaylists
                    } catch {
                        return []
                    }
                }
            }
            
            for await playlists in group {
                allPlaylists.append(contentsOf: playlists)
            }
            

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
    
    // Public accessor for cross-platform services
    func isConnected(to platform: MusicPlatform) -> Bool {
        return isPlatformConnected(platform)
    }
    
    // MARK: - Enhanced Cross-Platform Matching
    
    /// Attempts to find ISRC code for a song by searching Spotify
    private func findISRCViaSpotify(for song: Song) async -> String? {
        // Skip if we already have an ISRC
        if let existingISRC = song.isrc, !existingISRC.isEmpty {
            return existingISRC
        }
        
        // Only try if Spotify is connected
        guard isPlatformConnected(.spotify) else { return nil }
        
        do {
            // Search Spotify with song metadata
            let searchQuery = "\(song.title) \(song.artist)"
            let spotifyResults = try await spotifyService.searchSongs(query: searchQuery, limit: 5)
            
            // Look for the best match using fuzzy matching
            for result in spotifyResults {
                if isGoodMatch(song: song, candidate: result), 
                   let isrc = result.isrc, !isrc.isEmpty {
        
                    return isrc
                }
            }
            
            return nil
            
        } catch {
            return nil
        }
    }
    
    /// Helper to determine if a candidate song is a good match
    private func isGoodMatch(song: Song, candidate: Song) -> Bool {
        let titleSimilarity = stringSimilarity(song.title.lowercased(), candidate.title.lowercased())
        let artistSimilarity = stringSimilarity(song.artist.lowercased(), candidate.artist.lowercased())
        
        // Require at least 80% similarity for both title and artist
        return titleSimilarity > 0.8 && artistSimilarity > 0.7
    }
    
    /// Simple string similarity using normalized Levenshtein distance
    private func stringSimilarity(_ s1: String, _ s2: String) -> Double {
        let longer = s1.count > s2.count ? s1 : s2
        let shorter = s1.count > s2.count ? s2 : s1
        
        if longer.isEmpty { return 1.0 }
        
        let editDistance = levenshteinDistance(longer, shorter)
        return (Double(longer.count) - Double(editDistance)) / Double(longer.count)
    }
    
    /// Calculate Levenshtein distance between two strings
    private func levenshteinDistance(_ s1: String, _ s2: String) -> Int {
        let s1Array = Array(s1)
        let s2Array = Array(s2)
        let s1Count = s1Array.count
        let s2Count = s2Array.count
        
        var matrix = Array(repeating: Array(repeating: 0, count: s2Count + 1), count: s1Count + 1)
        
        for i in 0...s1Count { matrix[i][0] = i }
        for j in 0...s2Count { matrix[0][j] = j }
        
        for i in 1...s1Count {
            for j in 1...s2Count {
                let cost = s1Array[i-1] == s2Array[j-1] ? 0 : 1
                matrix[i][j] = min(
                    matrix[i-1][j] + 1,      // deletion
                    matrix[i][j-1] + 1,      // insertion
                    matrix[i-1][j-1] + cost  // substitution
                )
            }
        }
        
        return matrix[s1Count][s2Count]
    }
}
