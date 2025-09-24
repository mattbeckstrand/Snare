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
    
    /// Normalized playback errors for consistent handling and messaging
    enum PlaybackError: Error {
        case notConnected
        case noMatchFound
        case platformFailure(String)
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
    
    // MARK: - Unified Recently Played (removed; use UnifiedSongService)
    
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
    
    // Dedup removed; use UnifiedSongService’s implementation
    
    // MARK: - Convenience Methods
    
    // Recently played helpers removed; use UnifiedSongService
    
    // Search helpers removed; use UnifiedSongService for cross-platform search
    
    // Store a song (unified interface)
    func storeSong(_ song: Song) async throws {
        try await musicService.storeSong(song)
    }
    
    /// Play a song on any connected platform. Enhanced with ISRC lookup via Spotify for better cross-platform matching.
    /// - Parameters:
    ///   - song: The requested song to play
    ///   - debugTag: Optional tag to identify the caller (e.g., "reels", "profile") for debugging
    func playSong(_ song: Song, debugTag: String? = nil) async throws {
        // Respect explicit content preference for playback
        let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
        if showExplicit == false, (song.isExplicit ?? false) {
            throw PlaybackError.platformFailure("Explicit content disabled in preferences")
        }
        let requestId = UUID().uuidString
        print("[Playback][start] id=\(requestId) tag=\(debugTag ?? "-") title=\(song.title) artist=\(song.artist) platforms=\(platformStatus())")
        // If the requested song is already playing, toggle pause
        if let current = currentSong, current.id == song.id, isPlaying {
            try await pausePlayback()
            print("[Playback][toggle-pause] id=\(requestId) tag=\(debugTag ?? "-") title=\(song.title)")
            return
        }
        // Show now playing UI immediately while we resolve playback
        currentSong = song
        isPlaying = true  // Show as playing immediately for better UX
        if let played = try await attemptPlaybackWithFallbacks(originalSong: song, requestId: requestId, debugTag: debugTag) {
            print("[Playback][success] id=\(requestId) tag=\(debugTag ?? "-") title=\(played.title) artist=\(played.artist)")
            return
        }
        // Reset state on failure
        currentSong = nil
        isPlaying = false
        print("[Playback][fail] id=\(requestId) tag=\(debugTag ?? "-") title=\(song.title) artist=\(song.artist)")
        throw NSError(domain: "MusicServiceManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unable to play this track on connected platforms."])
    }

    func pausePlayback() async throws {
        let requestId = UUID().uuidString
        if let current = currentSong {
            if let _ = current.spotifyId, isPlatformConnected(.spotify) {
                try? await spotifyService.pause()
            }
            if let _ = current.appleMusicId, isPlatformConnected(.appleMusic) {
                try? await appleMusicService.pause()
            }
        }
        isPlaying = false
        if let current = currentSong {
            print("[Playback][paused] id=\(requestId) title=\(current.title) artist=\(current.artist)")
        } else {
            print("[Playback][paused] id=\(requestId) title=- artist=-")
        }
    }

    func resumePlayback() async throws {
        let requestId = UUID().uuidString
        if let current = currentSong {
            if let _ = current.spotifyId, isPlatformConnected(.spotify) {
                try? await spotifyService.resume()
            }
            if let _ = current.appleMusicId, isPlatformConnected(.appleMusic) {
                try? await appleMusicService.resume()
            }
        }
        isPlaying = true
        if let current = currentSong {
            print("[Playback][resumed] id=\(requestId) title=\(current.title) artist=\(current.artist)")
        } else {
            print("[Playback][resumed] id=\(requestId) title=- artist=-")
        }
    }

    // MARK: - Private playback coordinator
    private func attemptPlaybackWithFallbacks(originalSong song: Song, requestId: String, debugTag: String?) async throws -> Song? {
        // 1. Try native playback first
        if let _ = song.spotifyId, isPlatformConnected(.spotify) {
            do {
                print("[Playback][try-native] id=\(requestId) tag=\(debugTag ?? "-") platform=Spotify title=\(song.title)")
                try await spotifyService.playSong(song)
                await seenSongsService.markSongAsSeen(songId: song.id, context: "reels")
                currentSong = song
                isPlaying = true
                return song
            } catch {
                print("[Playback][native-failed] id=\(requestId) platform=Spotify error=\(error.localizedDescription)")
            }
        }
        if let _ = song.appleMusicId, isPlatformConnected(.appleMusic) {
            do {
                print("[Playback][try-native] id=\(requestId) tag=\(debugTag ?? "-") platform=AppleMusic title=\(song.title)")
                try await appleMusicService.playSong(song)
                await seenSongsService.markSongAsSeen(songId: song.id, context: "reels")
                currentSong = song
                isPlaying = true
                return song
            } catch {
                print("[Playback][native-failed] id=\(requestId) platform=AppleMusic error=\(error.localizedDescription)")
            }
        }

        // 2. Enhanced fallback: try to get ISRC first, then use title+artist
        let isrcQuery = await findISRCViaSpotify(for: song)
        if let isrc = isrcQuery {
            print("[Playback][isrc] id=\(requestId) tag=\(debugTag ?? "-") found=\(isrc)")
        } else {
            print("[Playback][isrc] id=\(requestId) tag=\(debugTag ?? "-") missing")
        }
        let titleArtistQuery = "\(song.title) \(song.artist)"
        
        // 3. Try Apple Music with both search strategies
        if isPlatformConnected(.appleMusic) {
            if let isrc = isrcQuery {
                do {
                    print("[Playback][try-am-isrc] id=\(requestId) q=\(isrc)")
                    let matches = try await appleMusicService.searchSongs(query: isrc, limit: 1)
                    if let match = matches.first {
                        try await appleMusicService.playSong(match)
                        await seenSongsService.markSongAsSeen(songId: match.id, context: "reels")
                        currentSong = match
                        isPlaying = true
                        return match
                    }
                } catch {
                    print("[Playback][am-isrc-failed] id=\(requestId) error=\(error.localizedDescription)")
                }
            }
            do {
                print("[Playback][try-am-title] id=\(requestId) q=\(titleArtistQuery)")
                let matches = try await appleMusicService.searchSongs(query: titleArtistQuery, limit: 1)
                if let match = matches.first {
                    try await appleMusicService.playSong(match)
                    await seenSongsService.markSongAsSeen(songId: match.id, context: "reels")
                    currentSong = match
                    isPlaying = true
                    return match
                }
            } catch {
                print("[Playback][am-title-failed] id=\(requestId) error=\(error.localizedDescription)")
            }
        }

        // 4. Try Spotify (avoid searching again if we already did)
        if isPlatformConnected(.spotify) && song.spotifyId == nil {
            do {
                print("[Playback][try-spotify-title] id=\(requestId) q=\(titleArtistQuery)")
                let matches = try await spotifyService.searchSongs(query: titleArtistQuery, limit: 1)
                if let match = matches.first {
                    try await spotifyService.playSong(match)
                    await seenSongsService.markSongAsSeen(songId: match.id, context: "reels")
                    currentSong = match
                    isPlaying = true
                    return match
                }
            } catch {
                print("[Playback][spotify-title-failed] id=\(requestId) error=\(error.localizedDescription)")
            }
        }

        return nil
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
    
    /// Get tracks from a specific playlist — use UnifiedSongService instead
    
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
                    return try await UnifiedSongService.shared.getPlaylistTracks(playlist: playlist)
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
