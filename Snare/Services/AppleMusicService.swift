import Foundation
import MusicKit
import SwiftUI
import OSLog

enum AppleMusicError: Error {
    case notAuthorized
    case apiError(String)
    case decodingError
}

@MainActor
final class AppleMusicService {
    static let shared = AppleMusicService()
    let authService = AppleMusicAuthService.shared
    private let logger = Logger(subsystem: "com.snare.app", category: "AppleMusicService")
    // Serialize concurrent recently-played fetches to avoid MusicKit cancellations (-999)
    private var recentlyPlayedInFlight: Task<[Song], Error>? = nil
    
    private init() {
    }
    
    // MARK: - Region Detection
    
    /// Get the user's Apple Music region for constructing URLs
    /// - Returns: Country code (e.g., "us", "uk", "ca") for Apple Music URLs
    private func getAppleMusicRegion() -> String {
        // Try to get the user's current region
        if let regionCode = Locale.current.region?.identifier.lowercased() {
            return regionCode
        }
        
        // Fallback to US if we can't determine region
        return "us"
    }
    
    // MARK: - Authorization & Subscription
    
    /// Check if user has an active Apple Music subscription
    /// - Returns: Boolean indicating subscription status
    func hasActiveSubscription() async -> Bool {
        do {
            let status = await MusicAuthorization.currentStatus
            guard status == .authorized else {
                return false
            }
            
            // Try to get subscription status
            let subscription = try await MusicSubscription.current
            return subscription.canPlayCatalogContent
        } catch {
            // If we can't check subscription status, assume false
            logger.warning("Could not check Apple Music subscription status: \(error.localizedDescription)")
            return false
        }
    }
    
    // MARK: - Search
    
    /// Search for songs, albums, and artists
    /// - Parameters:
    ///   - query: The search term
    ///   - limit: Maximum number of results (default: 25)
    /// - Returns: Search results containing songs, albums, and artists
    func search(query: String, limit: Int = 25) async throws -> MusicCatalogSearchResponse {
        let status = await MusicAuthorization.request()
        guard status == .authorized else {
            throw AppleMusicError.apiError("Apple Music authorization denied. Please check your subscription and device settings.")
        }
        guard await authService.isAuthorized() else {
            throw AppleMusicError.apiError("Apple Music account not authorized or no active subscription. Please sign in and subscribe to Apple Music.")
        }
        var searchRequest = MusicCatalogSearchRequest(term: query, types: [
            MusicKit.Song.self,
            MusicKit.Album.self,
            MusicKit.Artist.self
        ])
        searchRequest.limit = limit
        do {
            let response = try await searchRequest.response()
            return response
        } catch let urlError as URLError {
            throw AppleMusicError.apiError("Network error: \(urlError.localizedDescription). Please check your internet connection.")
        } catch {
            throw AppleMusicError.apiError("Unexpected error: \(error.localizedDescription). Please try again later.")
        }
    }
    
    /// Search for songs and convert them to app Song models
    /// - Parameters:
    ///   - query: The search term
    ///   - limit: Maximum number of results (default: 25)
    /// - Returns: Array of app Song models
    func searchSongs(query: String, limit: Int = 25) async throws -> [Song] {
        let status = await MusicAuthorization.request()
        guard status == .authorized else {
            throw AppleMusicError.apiError("Apple Music authorization denied. Please check your subscription and device settings.")
        }
        guard await authService.isAuthorized() else {
            throw AppleMusicError.apiError("Apple Music account not authorized or no active subscription. Please sign in and subscribe to Apple Music.")
        }
        var searchRequest = MusicCatalogSearchRequest(term: query, types: [MusicKit.Song.self])
        searchRequest.limit = limit
        do {
            let response = try await searchRequest.response()
            var songs: [Song] = []
            for song in response.songs {
                let songResult = await convertToAppSong(song)
                songs.append(songResult)
            }
            return songs
        } catch let urlError as URLError {
            throw AppleMusicError.apiError("Network error: \(urlError.localizedDescription). Please check your internet connection.")
        } catch {
            throw AppleMusicError.apiError("Unexpected error: \(error.localizedDescription). Please try again later.")
        }
    }
    
    /// Search for albums and convert them to app Album models
    /// - Parameter query: The search term
    /// - Returns: Array of app Album models
    func searchAlbums(query: String, limit: Int = 25) async throws -> [Album] {
        let status = await MusicAuthorization.request()
        guard status == .authorized else {
            throw AppleMusicError.apiError("Apple Music authorization denied. Please check your subscription and device settings.")
        }
        guard await authService.isAuthorized() else {
            throw AppleMusicError.apiError("Apple Music account not authorized or no active subscription. Please sign in and subscribe to Apple Music.")
        }
        var searchRequest = MusicCatalogSearchRequest(term: query, types: [MusicKit.Album.self])
        searchRequest.limit = limit
        do {
            let response = try await searchRequest.response()
            var albums: [Album] = []
            for album in response.albums {
                let albumResult = await convertToAppAlbum(album)
                albums.append(albumResult)
            }
            return albums
        } catch let urlError as URLError {
            throw AppleMusicError.apiError("Network error: \(urlError.localizedDescription). Please check your internet connection.")
        } catch {
            throw AppleMusicError.apiError("Unexpected error: \(error.localizedDescription). Please try again later.")
        }
    }
    
    /// Search for artists and return their names
    /// - Parameter query: The search term
    /// - Returns: Array of artist names
    func searchArtists(query: String, limit: Int = 25) async throws -> [Artist] {
        let status = await MusicAuthorization.request()
        guard status == .authorized else {
            throw AppleMusicError.apiError("Apple Music authorization denied. Please check your subscription and device settings.")
        }
        guard await authService.isAuthorized() else {
            throw AppleMusicError.apiError("Apple Music account not authorized or no active subscription. Please sign in and subscribe to Apple Music.")
        }
        var searchRequest = MusicCatalogSearchRequest(term: query, types: [MusicKit.Artist.self])
        searchRequest.limit = limit
        do {
            let response = try await searchRequest.response()
            return response.artists.map { Artist(id: $0.id.rawValue, name: $0.name, artworkURL: $0.artwork?.url(width: 200, height: 200)?.absoluteString, genres: $0.genreNames) }
        } catch let urlError as URLError {
            throw AppleMusicError.apiError("Network error: \(urlError.localizedDescription). Please check your internet connection.")
        } catch {
            throw AppleMusicError.apiError("Unexpected error: \(error.localizedDescription). Please try again later.")
        }
    }
    
    // MARK: - Recently Played
    
    /// Get the user's recently played items with detailed information
    /// - Parameter limit: Maximum number of items to return
    /// - Returns: Array of recently played songs with full details
    func getRecentlyPlayed(limit: Int = 20) async throws -> [Song] {
        // If a fetch is already in-flight, reuse its result to prevent the other request from being cancelled by MusicKit
        if let inFlight = recentlyPlayedInFlight {

            let songs = try await inFlight.value
            return Array(songs.prefix(limit))
        }
        
        // Start a single shared task for concurrent callers
        let task = Task<[Song], Error> { [weak self] in
            guard let self = self else { return [] }
            return try await self.fetchRecentlyPlayedInternal(limit: limit)
        }
        recentlyPlayedInFlight = task
        defer { recentlyPlayedInFlight = nil }
        
        return try await task.value
    }

    private func fetchRecentlyPlayedInternal(limit: Int) async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        
        do {

            var request = MusicRecentlyPlayedRequest<MusicKit.Song>()
            request.limit = limit
            
            let response = try await request.response()
        
            if response.items.isEmpty {

                return []
            }
            
            // Since Apple Music doesn't provide playedAt timestamps, we'll estimate them
            // by assigning recent timestamps in reverse chronological order
            let now = Date()
            let timeInterval = floor(now.timeIntervalSinceReferenceDate / 300.0) * 300.0
            let stableDate = Date(timeIntervalSinceReferenceDate: timeInterval)
            var songs: [Song] = []
            for (index, song) in response.items.enumerated() {
                // Estimate playedAt by subtracting minutes from now for each song
                // More recent songs (lower index) get more recent timestamps
                let estimatedPlayedAt = stableDate.addingTimeInterval(-Double(index * 3 * 60)) // 3 minutes apart
                let convertedSong = await convertToAppSong(song, playedAt: estimatedPlayedAt)
                songs.append(convertedSong)
                let amId = convertedSong.appleMusicId ?? convertedSong.id.uuidString
                let title = convertedSong.title
                let artist = convertedSong.artist
                let ts = convertedSong.playedAt?.ISO8601Format() ?? "nil"

            }

            return songs
            
        } catch {

            throw AppleMusicError.apiError("Failed to fetch recently played: \(error.localizedDescription)")
        }
    }
    
    /// Get detailed information about a specific song
    /// - Parameter id: The Apple Music ID of the song
    /// - Returns: Detailed song information
    func getSongDetails(id: String) async throws -> Song {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        do {
            let musicId = MusicItemID(id)
            let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: musicId)
            let response = try await request.response()
            guard let song = response.items.first else {
                throw AppleMusicError.apiError("Song not found")
            }
            return await convertToAppSong(song)
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
    }
    
    /// Get the user's playlists converted to our app's Playlist model
    /// This includes both personal library playlists and some curated Apple Music playlists
    /// - Returns: Array of user's accessible playlists
    func getUserPlaylists() async throws -> [Playlist] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        var allPlaylists: [Playlist] = []
        
        // First, try to get user's personal library playlists
        do {
            let libraryPlaylists = try await getUserLibraryPlaylists()
            allPlaylists.append(contentsOf: libraryPlaylists)

        } catch {
            logger.warning("Apple Music: Could not fetch library playlists: \(error.localizedDescription)")
        }
        
        // Then add some curated Apple Music playlists as well
        do {
            let curatedPlaylists = try await getFallbackPublicPlaylists()
            allPlaylists.append(contentsOf: curatedPlaylists)

        } catch {
            logger.warning("Apple Music: Could not fetch curated playlists: \(error.localizedDescription)")
        }
        

        return allPlaylists
    }
    
    /// Get user's personal library playlists using MusicKit library access
    /// - Returns: Array of user's personal playlists
    private func getUserLibraryPlaylists() async throws -> [Playlist] {
        // Use MusicLibraryRequest to get user's personal playlists
        let libraryRequest = MusicLibraryRequest<MusicKit.Playlist>()
        let libraryResponse = try await libraryRequest.response()
        
        var playlists: [Playlist] = []
        
        for playlist in libraryResponse.items {
            let convertedPlaylist = await convertAppleMusicPlaylistToApp(playlist, isLibraryPlaylist: true)
            playlists.append(convertedPlaylist)
        }
        
        return playlists
    }
    
    /// Get fallback public playlists when the main request fails
    /// - Returns: Array of fallback public playlists
    private func getFallbackPublicPlaylists() async throws -> [Playlist] {
        // Well-known public Apple Music playlist IDs
        let publicPlaylistIds = [
            "pl.d25f5d1181894928af76c85c967f8f31", // Today's Hits
            "pl.f4d106fed2bd41149aaacabb233eb5eb", // Today's Country
            "pl.5ee8333dbe944d9f9151e97d92d1ead9", // RapLife
            "pl.06274a9a1d0a4ca0ab0e5d9e42a5b4b4", // Pop Rising
            "pl.2b0e6e332fdf4b7a91164da3162127b5"  // Chill Hits
        ]
        
        var playlists: [Playlist] = []
        
        for playlistId in publicPlaylistIds {
            do {
                let musicId = MusicItemID(playlistId)
                let request = MusicCatalogResourceRequest<MusicKit.Playlist>(matching: \.id, equalTo: musicId)
                let response = try await request.response()
                
                if let playlist = response.items.first {
                    let convertedPlaylist = await convertAppleMusicPlaylistToApp(playlist, isLibraryPlaylist: false)
                    playlists.append(convertedPlaylist)
                }
            } catch {
                // Continue with other playlists if one fails
                continue
            }
        }
        
        return playlists
    }
    
    /// Convert Apple Music MusicKit.Playlist to our app's Playlist model
    /// - Parameters:
    ///   - playlist: The MusicKit playlist
    ///   - isLibraryPlaylist: Whether this is a user's library playlist or catalog playlist
    /// - Returns: Our app's Playlist model
    private func convertAppleMusicPlaylistToApp(_ playlist: MusicKit.Playlist, isLibraryPlaylist: Bool = false) async -> Playlist {
        let artworkUrl = await getAppleMusicPlaylistArtworkUrl(playlist)
        
        // Try to get track count by loading tracks if not already loaded
        let trackCount: Int
        do {
            let detailedPlaylist = try await playlist.with([.tracks])
            trackCount = detailedPlaylist.tracks?.count ?? 0
        } catch {
            // If we can't load tracks, default to 0
            trackCount = 0
        }
        
        // Determine owner and public status based on playlist type
        let owner: String
        let isPublic: Bool
        
        if isLibraryPlaylist {
            owner = "You" // User's own playlist
            // Mark library playlists as public since users are explicitly choosing to share them
            isPublic = true
        } else {
            owner = playlist.curatorName ?? "Apple Music"
            isPublic = true // Catalog playlists are public
        }
        
        return Playlist(
            id: playlist.id.rawValue,
            name: playlist.name,
            description: playlist.description,
            artworkUrl: artworkUrl,
            owner: owner,
            platform: "apple_music",
            platformId: playlist.id.rawValue,
            trackCount: trackCount,
            isPublic: isPublic,
            createdAt: nil,
            updatedAt: nil
        )
    }
    
    /// Get artwork URL for Apple Music playlist
    /// - Parameter playlist: The MusicKit playlist
    /// - Returns: Artwork URL string
    private func getAppleMusicPlaylistArtworkUrl(_ playlist: MusicKit.Playlist) async -> String? {
        if let artwork = playlist.artwork {
            if let url = artwork.url(width: 300, height: 300) {
                return url.absoluteString
            }
        }
        return nil
    }
    
    // MARK: - Playlist Validation
    
    /// Validate if a playlist ID is likely to be valid
    /// - Parameter playlistId: The playlist ID to validate
    /// - Returns: True if the ID appears valid
    private func isValidPlaylistId(_ playlistId: String) -> Bool {
        // Apple Music playlist IDs are typically alphanumeric and not empty
        guard !playlistId.isEmpty,
              playlistId.count >= 10, // Most Apple Music IDs are longer
              playlistId.range(of: "^[a-zA-Z0-9._-]+$", options: .regularExpression) != nil else {
            return false
        }
        return true
    }
    
    /// Get tracks from a specific playlist with validation
    /// - Parameter playlistId: The Apple Music playlist ID
    /// - Returns: Array of songs in the playlist
    func getPlaylistTracks(playlistId: String) async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        // Validate playlist ID before attempting to fetch
        guard isValidPlaylistId(playlistId) else {
            throw AppleMusicError.apiError("Invalid playlist ID format")
        }
        
        let musicId = MusicItemID(playlistId)
        
        // First try library access (for user's personal playlists)
        do {
            let libraryRequest = MusicLibraryRequest<MusicKit.Playlist>()
            let libraryResponse = try await libraryRequest.response()
            
            if let libraryPlaylist = libraryResponse.items.first(where: { $0.id == musicId }) {
                // Found in library - load tracks
                let detailedPlaylist = try await libraryPlaylist.with([.tracks])
                var songs: [Song] = []
                
                if let tracks = detailedPlaylist.tracks {
                    for track in tracks {
                        let song = await convertTrackToAppSong(track)
                        songs.append(song)
                    }
                }
                

                return songs
            }
        } catch {
            logger.warning("Apple Music: Could not access library playlist: \(error.localizedDescription)")
        }
        
        // If not found in library, try catalog access (for curated playlists)
        do {
            let catalogRequest = MusicCatalogResourceRequest<MusicKit.Playlist>(matching: \.id, equalTo: musicId)
            let catalogResponse = try await catalogRequest.response()
            
            guard let playlist = catalogResponse.items.first else {
                throw AppleMusicError.apiError("Playlist not found in Apple Music catalog or library.")
            }
            
            // Load tracks for catalog playlist
            let detailedPlaylist = try await playlist.with([.tracks])
            var songs: [Song] = []
            
            if let tracks = detailedPlaylist.tracks {
                for track in tracks {
                    let song = await convertTrackToAppSong(track)
                    songs.append(song)
                }
            }
            

            return songs
            
        } catch let musicError as MusicDataRequest.Error {
            // Handle specific Apple Music API errors
            switch musicError.status {
            case 404:
                throw AppleMusicError.apiError("This playlist is not available in Apple Music catalog or library.")
            case 403:
                throw AppleMusicError.apiError("Access to this playlist is restricted.")
            case 401:
                throw AppleMusicError.notAuthorized
            default:
                throw AppleMusicError.apiError("Failed to load playlist: \(musicError.localizedDescription)")
            }
        } catch {
            // Handle any other errors
            throw AppleMusicError.apiError("Failed to load playlist: \(error.localizedDescription)")
        }
    }
    
    /// Get tracks from a public playlist without requiring user authentication
    /// - Parameter playlistId: The Apple Music playlist ID
    /// - Returns: Array of songs in the playlist
    func getPublicPlaylistTracks(playlistId: String) async throws -> [Song] {
        // Validate playlist ID before attempting to fetch
        guard isValidPlaylistId(playlistId) else {
            throw AppleMusicError.apiError("Invalid playlist ID format")
        }
        
        let musicId = MusicItemID(playlistId)
        
        // Try catalog access for public playlists (no authentication required)
        do {
            let catalogRequest = MusicCatalogResourceRequest<MusicKit.Playlist>(matching: \.id, equalTo: musicId)
            let catalogResponse = try await catalogRequest.response()
            
            guard let playlist = catalogResponse.items.first else {
                throw AppleMusicError.apiError("This Apple Music playlist is not available in the public catalog. Personal playlists need to be shared publicly to be accessible.")
            }
            
            // Load tracks for catalog playlist
            let detailedPlaylist = try await playlist.with([.tracks])
            var songs: [Song] = []
            
            if let tracks = detailedPlaylist.tracks {
                for track in tracks {
                    let song = await convertTrackToAppSong(track)
                    songs.append(song)
                }
            }
            

            return songs
            
        } catch let musicError as MusicDataRequest.Error {
            // Handle specific Apple Music API errors
            switch musicError.status {
            case 404:
                throw AppleMusicError.apiError("This Apple Music playlist is not available in the public catalog. Personal playlists need to be shared publicly to be accessible.")
            case 403:
                throw AppleMusicError.apiError("This Apple Music playlist is private and cannot be accessed. The playlist owner needs to make it public.")
            default:
                throw AppleMusicError.apiError("Failed to load Apple Music playlist: \(musicError.localizedDescription)")
            }
        } catch {
            // Handle any other errors
            throw AppleMusicError.apiError("Failed to load Apple Music playlist: \(error.localizedDescription)")
        }
    }
    
    /// Get a specific song from the user's library by Apple Music ID
    /// - Parameter id: The Apple Music ID of the song
    /// - Returns: The MusicKit song if found in the user's library, nil otherwise
    func getLibrarySong(id: String) async throws -> MusicKit.Song? {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        do {
            let musicId = MusicItemID(id)
            let request = MusicLibraryRequest<MusicKit.Song>()
            let response = try await request.response()
            
            // Find the song with matching ID in the user's library
            return response.items.first { $0.id == musicId }
        } catch {
            // If the song is not in the library, try getting it from catalog instead
            do {
                let musicId = MusicItemID(id)
                let catalogRequest = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: musicId)
                let catalogResponse = try await catalogRequest.response()
                return catalogResponse.items.first
            } catch {
                throw AppleMusicError.apiError(error.localizedDescription)
            }
        }
    }
    
    // MARK: - Playback
    
    /// Start playing a song
    /// - Parameter song: The song to play
    func playSong(_ song: Song) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        guard let appleMusicId = song.appleMusicId else {
            throw AppleMusicError.apiError("No Apple Music ID available for this song")
        }
        
        let musicId = MusicItemID(appleMusicId)
        let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: musicId)
        let response = try await request.response()
        
        guard let musicKitSong = response.items.first else {
            throw AppleMusicError.apiError("Song not found")
        }
        
        let player = ApplicationMusicPlayer.shared
        try await player.queue = [musicKitSong]
        try await player.play()
        
        // Store in recently played
        await ListeningHistoryService.shared.storeRecentlyPlayed(song, source: "apple_music")
    }
    
    // MARK: - Library Management
    
    /// Add a song to the user's library
    /// - Parameter song: The song to add
    func addToLibrary(_ song: MusicKit.Song) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        do {
            try await MusicLibrary.shared.add(song)
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
    }
    
    /// Robust add-to-library for an app `Song` using multiple strategies
    /// - Parameter appSong: Our app's Song model
    func addSongToLibrary(_ appSong: Song) async throws {
        // Ensure authorization
        if await authService.isAuthorized() == false {
            let status = await MusicAuthorization.request()
            guard status == .authorized else { throw AppleMusicError.notAuthorized }
        }
        
        // Attempt to resolve a MusicKit.Song
        var candidate: MusicKit.Song? = nil
        
        // 1) Try by Apple Music ID if available
        if let appleMusicId = appSong.appleMusicId, !appleMusicId.isEmpty {
            do {
                let req = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: MusicItemID(appleMusicId))
                let res = try await req.response()
                candidate = res.items.first
            } catch {
                // continue to other strategies
            }
        }
        
        // 2) Try by ISRC (some searches can match on ISRC)
        if candidate == nil, let isrc = appSong.isrc, !isrc.isEmpty {
            do {
                var search = MusicCatalogSearchRequest(term: isrc, types: [MusicKit.Song.self])
                search.limit = 1
                let response = try await search.response()
                candidate = response.songs.first
            } catch {
            }
        }
        
        // 3) Fallback to title + artist search
        if candidate == nil {
            do {
                var search = MusicCatalogSearchRequest(term: "\(appSong.title) \(appSong.artist)", types: [MusicKit.Song.self])
                search.limit = 1
                let response = try await search.response()
                candidate = response.songs.first
            } catch {
            }
        }
        
        guard let musicKitSong = candidate else {
            throw AppleMusicError.apiError("Unable to resolve song in Apple Music catalog")
        }
        
        // Try to add to the user's library
        do {
            try await MusicLibrary.shared.add(musicKitSong)
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
    }
    
    /// Creates a new playlist in the user's library and adds tracks to it.
    /// - Parameters:
    ///   - name: The name for the new playlist.
    ///   - description: An optional description for the playlist.
    ///   - tracks: An array of `Song` objects to add.
    func addPlaylistToLibrary(name: String, description: String?, tracks: [Song]) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }

        // 1. Find the `MusicKit.Song` equivalents for our app's `Song` models.
        var appleSongs: [MusicKit.Song] = []
        for track in tracks {
            var musicKitSong: MusicKit.Song?

            // Try to find song by existing Apple Music ID first
            if let appleMusicId = track.appleMusicId {
                do {
                    let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: MusicItemID(appleMusicId))
                    let response = try await request.response()
                    musicKitSong = response.items.first
                } catch {
                    logger.warning("Could not find Apple Music track for ID \(appleMusicId): \(error.localizedDescription)")
                }
            }
            
            // If not found by ID, or no ID was present, search by title and artist
            if musicKitSong == nil {
                do {
                    var searchRequest = MusicCatalogSearchRequest(term: "\(track.title) \(track.artist)", types: [MusicKit.Song.self])
                    searchRequest.limit = 1
                    let response = try await searchRequest.response()
                    musicKitSong = response.songs.first
                } catch {
                    logger.warning("Could not search for Apple Music track '\(track.title)': \(error.localizedDescription)")
                }
            }
            
            if let foundSong = musicKitSong {
                appleSongs.append(foundSong)
            }
        }
        
        guard !appleSongs.isEmpty else {
            throw AppleMusicError.apiError("No valid Apple Music tracks found to add.")
        }

        // 2. Create the new playlist in the user's library.
        let newPlaylist = try await MusicLibrary.shared.createPlaylist(
            name: name,
            description: description
        )

        // 3. Add tracks to the new playlist all at once using MusicKit.Song type.
        // Add each song individually to avoid conformance issues
        for song in appleSongs {
            try await MusicLibrary.shared.add(song, to: newPlaylist)
        }
    }
    
    // MARK: - Helpers
    
    /// Convert an Apple Music Track to our app's Song model
    /// - Parameter track: The Apple Music track
    /// - Returns: Our app's Song model
    private func convertTrackToAppSong(_ track: MusicKit.Track) async -> Song {
        // UUIDv5 URL namespace: 6ba7b811-9dad-11d1-80b4-00c04fd430c8
        let urlNamespace = UUID(uuidString: "6ba7b811-9dad-11d1-80b4-00c04fd430c8")!
        let stableId = UUIDv5.namespaceUUID(namespace: urlNamespace, name: "applemusic:\(track.id.rawValue)")
        
        // Defensive required field mapping
        let title = track.title.isEmpty ? "" : track.title
        let rawArtist = track.artistName.isEmpty ? "" : track.artistName
        let artistNamesArr: [String] = ArtistParser.split(rawArtist)
        let artist = artistNamesArr.first ?? rawArtist
        let album = track.albumTitle ?? ""
        

        
        // Prioritize Apple Music's native artwork (fast), fallback to MusicBrainz only if needed
        let albumArtUrl = await getAppleMusicTrackArtworkUrl(from: track, artist: artist, album: album)
        
        let duration = track.duration ?? 0
        let genre = track.genreNames.first ?? ""
        let releaseDate = track.releaseDate ?? Date()
        let createdAt = Date()
        
        return Song(
            id: stableId,
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: duration,
            genre: genre,
            releaseDate: releaseDate,
            createdAt: createdAt,
            spotifyId: nil,
            appleMusicId: track.id.rawValue,
            previewUrl: track.previewAssets?.first?.url?.absoluteString ?? "",
            externalUrls: ["apple_music": "https://music.apple.com/\(getAppleMusicRegion())/song/\(track.id.rawValue)"],
            playedAt: nil,
            isrc: nil, // Apple Music doesn't provide ISRC through MusicKit
            artistIDs: nil,
            artistNames: artistNamesArr
        )
    }

    /// Convert an Apple Music Song to our app's Song model
    /// - Parameter appleSong: The Apple Music song
    /// - Returns: Our app's Song model
    private func convertToAppSong(_ appleSong: MusicKit.Song, playedAt: Date? = nil) async -> Song {
        // UUIDv5 URL namespace: 6ba7b811-9dad-11d1-80b4-00c04fd430c8
        let urlNamespace = UUID(uuidString: "6ba7b811-9dad-11d1-80b4-00c04fd430c8")!
        let stableId = UUIDv5.namespaceUUID(namespace: urlNamespace, name: "applemusic:\(appleSong.id.rawValue)")
        // Defensive required field mapping
        let title = appleSong.title.isEmpty ? "" : appleSong.title
        let rawArtist = appleSong.artistName.isEmpty ? "" : appleSong.artistName
        let artistNamesArr: [String] = ArtistParser.split(rawArtist)
        let artist = artistNamesArr.first ?? rawArtist
        let album = appleSong.albumTitle ?? ""
        

        
        // Prioritize Apple Music's native artwork (fast), fallback to MusicBrainz only if needed
        let albumArtUrl = await getAppleMusicArtworkUrl(from: appleSong, artist: artist, album: album)
        
        let duration = appleSong.duration ?? 0
        let genre = appleSong.genreNames.first ?? ""
        let releaseDate = appleSong.releaseDate ?? Date()
        let createdAt = Date()
        
        return Song(
            id: stableId,
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: duration,
            genre: genre,
            releaseDate: releaseDate,
            createdAt: createdAt,
            spotifyId: nil,
            appleMusicId: appleSong.id.rawValue,
            previewUrl: appleSong.previewAssets?.first?.url?.absoluteString ?? "",
            externalUrls: ["apple_music": "https://music.apple.com/\(getAppleMusicRegion())/song/\(appleSong.id.rawValue)"],
            playedAt: playedAt,
            isrc: nil, // Apple Music doesn't provide ISRC through MusicKit
            artistIDs: nil,
            artistNames: artistNamesArr
        )
    }
    
    private func convertToAppAlbum(_ album: MusicKit.Album) async -> Album {
        // Prioritize Apple Music's native artwork (fast), fallback to MusicBrainz only if needed
        let artworkUrl = await getAppleMusicAlbumArtworkUrl(from: album, artist: album.artistName, album: album.title)
        
        return Album(
            id: UUID(),
            title: album.title,
            artist: album.artistName,
            artworkUrl: artworkUrl,
            releaseDate: album.releaseDate,
            totalTracks: album.trackCount,
            genres: album.genreNames,
            createdAt: Date(),
            appleMusicId: album.id.rawValue,
            spotifyId: nil,
            previewUrl: nil,
            externalUrls: ["apple_music": "https://music.apple.com/\(getAppleMusicRegion())/album/\(album.id.rawValue)"]
        )
    }
    
    /// Fetch recently played tracks from backend Apple Music API and map to Song model
    struct AppleMusicPlayEvent: Codable {
        let id: String
        let type: String
        let attributes: AppleMusicPlayEventAttributes
    }
    struct AppleMusicPlayEventAttributes: Codable {
        let name: String
        let artistName: String
        let albumName: String?
        let durationInMillis: Int?
        let artwork: Artwork?
        let playParams: PlayParams?
        let playedDate: String // ISO8601 timestamp
    }
    struct PlayParams: Codable {
        let id: String
        let kind: String
    }
    struct Artwork: Codable {
        let url: String
        let width: Int?
        let height: Int?
    }
    struct AppleMusicRecentlyPlayedResponse: Codable {
        let data: [AppleMusicPlayEvent]
    }

    func fetchRecentlyPlayedFromBackend(userToken: String, completion: @escaping (Result<[Song], Error>) -> Void) {
        guard let url = URL(string: "https://YOUR_BACKEND_URL/applemusic/recently-played") else {
            completion(.failure(NSError(domain: "AppleMusic", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid backend URL"])))
            return
        }
        var request = URLRequest(url: url)
        request.setValue(userToken, forHTTPHeaderField: "music-user-token")
        request.httpMethod = "GET"
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data else {
                completion(.failure(NSError(domain: "AppleMusic", code: 3, userInfo: [NSLocalizedDescriptionKey: "No data from backend"])))
                return
            }
            do {
                let apiResponse = try JSONDecoder().decode(AppleMusicRecentlyPlayedResponse.self, from: data)
                let isoFormatter = ISO8601DateFormatter()
                
                // Process songs with async artwork loading
                Task {
                    let songs = await withTaskGroup(of: Song?.self) { group in
                        var result: [Song] = []
                        
                        for event in apiResponse.data {
                            group.addTask {
                                let attr = event.attributes
                                let playedAt = isoFormatter.date(from: attr.playedDate)
                                
                                // ✅ FIX: Use stable UUIDv5 instead of random UUID
                                // Generate stable ID based on Apple Music ID from the event
                                let urlNamespace = UUID(uuidString: "6ba7b811-9dad-11d1-80b4-00c04fd430c8")!
                                let stableId = UUIDv5.namespaceUUID(namespace: urlNamespace, name: "applemusic:\(event.id)")
                                
                                // Use Apple Music artwork if available, otherwise fallback to MusicBrainz
                                let albumArtUrl = await self.getAppleMusicBackendArtworkUrl(
                                    artwork: attr.artwork,
                                    artist: attr.artistName,
                                    album: attr.albumName ?? ""
                                )
                                
                                return Song(
                                    id: stableId, // ✅ Now uses stable UUID instead of UUID()
                                    title: attr.name,
                                    artist: attr.artistName,
                                    album: attr.albumName ?? "",
                                    albumArtUrl: albumArtUrl,  
                                    duration: Double(attr.durationInMillis ?? 0) / 1000.0,
                                    genre: nil,
                                    releaseDate: nil,
                                    createdAt: Date(),
                                    spotifyId: nil,
                                    appleMusicId: event.id,
                                    previewUrl: nil,
                                    externalUrls: ["apple_music": "https://music.apple.com/\(await self.getAppleMusicRegion())/song/\(event.id)"],
                                    playedAt: playedAt,
                                    isrc: nil // Apple Music doesn't provide ISRC through backend API
                                )
                            }
                        }
                        
                        for await song in group {
                            if let song = song {
                                result.append(song)
                            }
                        }
                        
                        return result
                    }
                    
                    await MainActor.run {
                        completion(.success(songs))
                    }
                }
            } catch {
                completion(.failure(error))
            }
        }
        task.resume()
    }
    
    /// Get artwork URL prioritizing Apple Music native artwork with MusicBrainz fallback
    private func getAppleMusicArtworkUrl(from song: MusicKit.Song, artist: String, album: String) async -> String {
        // Try Apple Music's native artwork first (fastest)
        if let artwork = song.artwork {
            let artworkUrl = artwork.url(width: 300, height: 300)?.absoluteString ?? ""
            if !artworkUrl.isEmpty {
                return artworkUrl
            }
        }
        
        // Fallback to iTunes search when Apple Music doesn't have artwork
        if !artist.isEmpty && !album.isEmpty {
            let searchTerm = "\(artist) \(album)"
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !itunesUrl.isEmpty {
                return itunesUrl
            }
        }
        
        // Try with just artist name
        if !artist.isEmpty {
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: artist, entity: "album")
            if !itunesUrl.isEmpty {
                return itunesUrl
            }
        }
        
        // Try with just song title
        if !song.title.isEmpty {
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: song.title, entity: "song")
            if !itunesUrl.isEmpty {
                return itunesUrl
            }
        }
        
        return ""
    }
    
    /// Get artwork URL for Apple Music albums with MusicBrainz fallback
    private func getAppleMusicAlbumArtworkUrl(from album: MusicKit.Album, artist: String, album albumName: String) async -> String {
        // Try Apple Music's native artwork first (fastest)
        if let artwork = album.artwork {
            let artworkUrl = artwork.url(width: 300, height: 300)?.absoluteString ?? ""
            if !artworkUrl.isEmpty {
                return artworkUrl
            }
        }
        
        // Fallback to MusicBrainz only when Apple Music doesn't have artwork
        return ""
    }
    
    /// Get artwork URL for backend Apple Music data with MusicBrainz fallback
    private func getAppleMusicBackendArtworkUrl(artwork: Artwork?, artist: String, album: String) async -> String {
        // Try Apple Music's backend artwork first (fastest)
        if let artwork = artwork, !artwork.url.isEmpty {
            // Apple Music backend typically provides template URLs like {w}x{h}bb.jpg
            let artworkUrl = artwork.url.replacingOccurrences(of: "{w}", with: "300").replacingOccurrences(of: "{h}", with: "300")
            return artworkUrl
        }
        
        // Fallback to MusicBrainz only when Apple Music doesn't have artwork
        return ""
    }
    
    /// Get artwork URL for Apple Music tracks with MusicBrainz fallback
    private func getAppleMusicTrackArtworkUrl(from track: MusicKit.Track, artist: String, album: String) async -> String {
        // Try Apple Music's native artwork first (fastest)
        if let artwork = track.artwork {
            let artworkUrl = artwork.url(width: 300, height: 300)?.absoluteString ?? ""
            if !artworkUrl.isEmpty {
                return artworkUrl
            }
        }
        
        // Fallback to MusicBrainz only when Apple Music doesn't have artwork
        return ""
    }
    
    /// Get album art URL with multiple fallback sources
    nonisolated private static func getAlbumArtUrl(primaryUrl: String?, artist: String, album: String, title: String) -> String {
        // Return primary URL if available and valid
        if let primaryUrl = primaryUrl, !primaryUrl.isEmpty {
            return primaryUrl
        }
        
        // Create a local SVG placeholder instead of relying on external services
        let displayText = album.isEmpty ? (title.isEmpty ? "♪" : String(title.prefix(2)).uppercased()) : String(album.prefix(2)).uppercased()
        
        // Generate a consistent color based on content
        let colors = ["4f46e5", "7c3aed", "db2777", "dc2626", "ea580c", "059669", "0891b2", "1d4ed8"]
        let content = "\(artist)\(album)\(title)"
        let colorIndex = abs(content.hashValue) % colors.count
        let bgColor = colors[colorIndex]
        
        // Create a simple SVG data URL (more reliable than external services)
        let svgString = """
        <svg width="300" height="300" xmlns="http://www.w3.org/2000/svg">
            <rect width="300" height="300" fill="#\(bgColor)"/>
            <text x="150" y="170" font-family="Arial, sans-serif" font-size="48" font-weight="bold" 
                  text-anchor="middle" fill="white">\(displayText)</text>
        </svg>
        """
        
        if let svgData = svgString.data(using: .utf8) {
            let base64 = svgData.base64EncodedString()
            return "data:image/svg+xml;base64,\(base64)"
        }
        
        // Ultimate fallback - empty string will show system placeholder
        return ""
    }
    
    // MARK: - Artist-specific methods
    
    /// Start playing songs by an artist
    /// - Parameter artistName: The name of the artist
    func playArtist(_ artistName: String) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        // Search for the artist first
        let response = try await search(query: artistName, limit: 1)
        guard let artist = response.artists.first else {
            throw AppleMusicError.apiError("Artist not found")
        }
        
        // Get top songs for the artist
        let topSongs = try await getArtistTopSongs(artistName: artistName)
        
        if let firstSong = topSongs.first {
            try await playSong(firstSong)
        } else {
            throw AppleMusicError.apiError("No songs found for artist")
        }
    }
    
    /// Get albums by an artist
    /// - Parameter artistName: The name of the artist
    /// - Returns: Array of albums by the artist
    func getArtistAlbums(artistName: String) async throws -> [Album] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        var searchRequest = MusicCatalogSearchRequest(term: artistName, types: [MusicKit.Album.self])
        // Apple Music search API caps the limit at 25 – set to the max allowed.
        searchRequest.limit = 25
        
        do {
            let response = try await searchRequest.response()
            var albums: [Album] = []
            
            // Filter albums to only include those by the specified artist
            for album in response.albums {
                if album.artistName.lowercased() == artistName.lowercased() {
                    let albumResult = await convertToAppAlbum(album)
                    albums.append(albumResult)
                }
            }
            
            return albums
        } catch {
            throw AppleMusicError.apiError("Failed to fetch artist albums: \(error.localizedDescription)")
        }
    }
    
    /// Get top songs by an artist
    /// - Parameter artistName: The name of the artist
    /// - Returns: Array of top songs by the artist
    func getArtistTopSongs(artistName: String) async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        var searchRequest = MusicCatalogSearchRequest(term: artistName, types: [MusicKit.Song.self])
        // Apple Music search API caps the limit at 25 – set to the max allowed.
        searchRequest.limit = 25
        
        do {
            let response = try await searchRequest.response()
            var songs: [Song] = []
            
            // Filter songs to only include those by the specified artist
            for song in response.songs {
                if song.artistName.lowercased() == artistName.lowercased() {
                    let songResult = await convertToAppSong(song)
                    songs.append(songResult)
                }
            }
            
            // Return the first 10 songs (top songs)
            return Array(songs.prefix(10))
        } catch {
            throw AppleMusicError.apiError("Failed to fetch artist top songs: \(error.localizedDescription)")
        }
    }
    
    /// Start playing an album
    /// - Parameter album: The album to play
    func playAlbum(_ album: Album) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        // Get tracks for the album
        let tracks = try await getAlbumTracks(albumName: album.title, artistName: album.artist)
        
        if let firstTrack = tracks.first {
            try await playSong(firstTrack)
        } else {
            throw AppleMusicError.apiError("No tracks found for album")
        }
    }
    
    /// Get tracks for an album
    /// - Parameters:
    ///   - albumName: The name of the album
    ///   - artistName: The name of the artist
    /// - Returns: Array of songs in the album
    func getAlbumTracks(albumName: String, artistName: String) async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        // Search for the album
        let searchQuery = "\(albumName) \(artistName)"
        var searchRequest = MusicCatalogSearchRequest(term: searchQuery, types: [MusicKit.Album.self])
        searchRequest.limit = 25
        
        do {
            let response = try await searchRequest.response()
            
            // Find the most relevant album
            guard let targetAlbum = response.albums.first(where: { album in
                album.title.lowercased() == albumName.lowercased() && 
                album.artistName.lowercased() == artistName.lowercased()
            }) ?? response.albums.first else {
                throw AppleMusicError.apiError("Album not found")
            }
            
            // Get tracks for the album
            let albumWithTracks = try await targetAlbum.with(.tracks)
            var songs: [Song] = []
            
            if let tracks = albumWithTracks.tracks {
                for track in tracks {
                    let song = await convertTrackToAppSong(track)
                    songs.append(song)
                }
            }
            
            return songs
        } catch {
            throw AppleMusicError.apiError("Failed to fetch album tracks: \(error.localizedDescription)")
        }
    }
    
    /// Get tracks for an album by Apple Music ID
    /// - Parameter albumId: The Apple Music ID of the album
    /// - Returns: Array of songs in the album
    func getAlbumTracks(albumId: String?) async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        guard let albumId = albumId else {
            throw AppleMusicError.apiError("No Apple Music ID provided")
        }
        
        do {
            let musicId = MusicItemID(albumId)
            let request = MusicCatalogResourceRequest<MusicKit.Album>(matching: \.id, equalTo: musicId)
            let response = try await request.response()
            
            guard let album = response.items.first else {
                throw AppleMusicError.apiError("Album not found")
            }
            
            // Get tracks for the album
            let albumWithTracks = try await album.with(.tracks)
            var songs: [Song] = []
            
            if let tracks = albumWithTracks.tracks {
                for track in tracks {
                    let song = await convertTrackToAppSong(track)
                    songs.append(song)
                }
            }
            
            return songs
        } catch {
            throw AppleMusicError.apiError("Failed to fetch album tracks: \(error.localizedDescription)")
        }
    }

    // MARK: - Library Management
    
    /// Add a track to the user's Apple Music library
    func addTrackToLibrary(trackId: String) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        do {
            let musicId = MusicItemID(trackId)
            let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: musicId)
            let response = try await request.response()
            
            guard let song = response.items.first else {
                throw AppleMusicError.apiError("Track not found")
            }
            
            // Add to user's library
            try await MusicLibrary.shared.add(song)
        } catch {
            throw AppleMusicError.apiError("Failed to add track to library: \(error.localizedDescription)")
        }
    }

    /// Add a track to library by searching the Apple Music catalog using title + artist
    func addToLibraryByTitleArtist(title: String, artist: String) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        do {
            var searchRequest = MusicCatalogSearchRequest(term: "\(title) \(artist)", types: [MusicKit.Song.self])
            searchRequest.limit = 1
            let response = try await searchRequest.response()
            guard let song = response.songs.first else {
                throw AppleMusicError.apiError("No matching Apple Music track found")
            }
            try await MusicLibrary.shared.add(song)
        } catch {
            throw AppleMusicError.apiError("Failed to add track to library: \(error.localizedDescription)")
        }
    }
    
    func fetchNewReleases(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        
        do {
            // Use Apple Music's Charts API for new releases - much better than Spotify's stale data
            var chartsRequest = MusicCatalogChartsRequest(kinds: [.mostPlayed], types: [MusicKit.Album.self])
            chartsRequest.limit = min(50, limit * 2)
            
            let chartsResponse = try await chartsRequest.response()
            
            // Get albums from the charts and filter for recent releases
            let currentDate = Date()
            let albums = chartsResponse.albumCharts.flatMap { chart in
                chart.items.compactMap { appleMusicAlbum -> (Album, Date)? in
                    let releaseDate = appleMusicAlbum.releaseDate ?? Date.distantPast
                    let daysSinceRelease = Calendar.current.dateComponents([.day], from: releaseDate, to: currentDate).day ?? 999
                    
                    // Prioritize albums from the last 3 months (90 days), but include up to 1 year if needed
                    let isRecent = daysSinceRelease <= 90
                    let isReasonablyNew = daysSinceRelease <= 365
                    
                    // Skip really old albums unless we don't have enough recent ones
                    guard isReasonablyNew else { return nil }
                    
                    let album = Album(
                        id: UUID(),
                        title: appleMusicAlbum.title,
                        artist: appleMusicAlbum.artistName,
                        artworkUrl: appleMusicAlbum.artwork?.url(width: 300, height: 300)?.absoluteString ?? "",
                        releaseDate: releaseDate,
                        totalTracks: appleMusicAlbum.trackCount,
                        genres: appleMusicAlbum.genreNames.first.map { [$0] },
                        createdAt: Date(),
                        appleMusicId: appleMusicAlbum.id.rawValue,
                        spotifyId: nil,
                        previewUrl: nil,
                        externalUrls: nil
                    )
                    
                    let recentFlag = isRecent ? "🔥" : "📅"
                    
                    // Return with priority score (recent albums get higher priority)
                    let priorityScore = isRecent ? daysSinceRelease : daysSinceRelease + 1000
                    return (album, releaseDate)
                }
            }
            
            // Sort by release date (most recent first) and apply offset/limit
            let sortedAlbums = albums.sorted { $0.1 > $1.1 }
            let startIndex = min(offset, sortedAlbums.count)
            let endIndex = min(startIndex + limit, sortedAlbums.count)
            let finalAlbums = startIndex < sortedAlbums.count ? Array(sortedAlbums[startIndex..<endIndex]).map { $0.0 } : []
            
            let mostRecentDays = sortedAlbums.first.map { Calendar.current.dateComponents([.day], from: $0.1, to: currentDate).day ?? 999 } ?? 999
            return finalAlbums
            
        } catch {
            
            // Fallback to search if charts fail
            var searchRequest = MusicCatalogSearchRequest(term: "2025 new album", types: [MusicKit.Album.self])
            searchRequest.limit = min(50, limit * 2)
            
            let searchResponse = try await searchRequest.response()
            let currentDate = Date()
            
            let albums = searchResponse.albums.compactMap { appleMusicAlbum -> (Album, Date)? in
                let releaseDate = appleMusicAlbum.releaseDate ?? Date.distantPast
                let daysSinceRelease = Calendar.current.dateComponents([.day], from: releaseDate, to: currentDate).day ?? 999
                
                // For search fallback, be more lenient with dates
                guard daysSinceRelease <= 365 else { return nil }
                
                let album = Album(
                    id: UUID(),
                    title: appleMusicAlbum.title,
                    artist: appleMusicAlbum.artistName,
                    artworkUrl: appleMusicAlbum.artwork?.url(width: 300, height: 300)?.absoluteString ?? "",
                    releaseDate: releaseDate,
                    totalTracks: appleMusicAlbum.trackCount,
                    genres: appleMusicAlbum.genreNames.first.map { [$0] },
                    createdAt: Date(),
                    appleMusicId: appleMusicAlbum.id.rawValue,
                    spotifyId: nil,
                    previewUrl: nil,
                    externalUrls: nil
                )
                
                return (album, releaseDate)
            }
            
            let sortedAlbums = albums.sorted { $0.1 > $1.1 }
            let startIndex = min(offset, sortedAlbums.count)
            let endIndex = min(startIndex + limit, sortedAlbums.count)
            let finalAlbums = startIndex < sortedAlbums.count ? Array(sortedAlbums[startIndex..<endIndex]).map { $0.0 } : []
            
            return finalAlbums
        }
    }
    
    func fetchPopularAlbums(limit: Int = 20, offset: Int = 0) async throws -> [Album] {
        
        // Don't check authorization for public data like popular albums
        // This prevents triggering Apple Music permission prompts for public content
        
        // For now, return empty array - Spotify will provide the popular albums
        // Apple Music's charts API is complex and requires more setup
        return []
    }
} 
