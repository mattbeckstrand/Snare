import Foundation
import MusicKit
import SwiftUI

enum AppleMusicError: Error {
    case notAuthorized
    case apiError(String)
    case decodingError
}

@MainActor
final class AppleMusicService {
    static let shared = AppleMusicService()
    let authService = AppleMusicAuthService.shared
    
    private init() {}
    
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
            Artist.self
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
            return response.songs.map { convertToAppSong($0) }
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
            return response.albums.map { convertToAppAlbum($0) }
        } catch let urlError as URLError {
            throw AppleMusicError.apiError("Network error: \(urlError.localizedDescription). Please check your internet connection.")
        } catch {
            throw AppleMusicError.apiError("Unexpected error: \(error.localizedDescription). Please try again later.")
        }
    }
    
    /// Search for artists and return their names
    /// - Parameter query: The search term
    /// - Returns: Array of artist names
    func searchArtists(query: String, limit: Int = 25) async throws -> [String] {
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
            return response.artists.map { $0.name }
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
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        var request = MusicRecentlyPlayedRequest<MusicKit.Song>()
        request.limit = limit
        let response = try await request.response()
        
        return response.items.map { song in
            convertToAppSong(song)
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
            return convertToAppSong(song)
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
    }
    
    /// Get the user's library playlists
    /// - Returns: Array of user's playlists
    func getLibraryPlaylists() async throws -> [MusicKit.Playlist] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        let request = MusicLibraryRequest<MusicKit.Playlist>()
        
        do {
            let response = try await request.response()
            return Array(response.items)
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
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
        await ListeningHistoryService.shared.storeRecentlyPlayed(song)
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
    
    // MARK: - Helpers
    
    /// Convert an Apple Music Song to our app's Song model
    /// - Parameter appleSong: The Apple Music song
    /// - Returns: Our app's Song model
    private func convertToAppSong(_ appleSong: MusicKit.Song) -> Song {
        Song(
            id: UUID(),
            title: appleSong.title,
            artist: appleSong.artistName,
            album: appleSong.albumTitle ?? "",
            albumArtUrl: appleSong.artwork?.url(width: 300, height: 300)?.absoluteString ?? "",
            duration: appleSong.duration ?? 0,
            genre: appleSong.genreNames.first ?? "",
            releaseDate: appleSong.releaseDate ?? Date(),
            createdAt: Date(),
            spotifyId: nil,
            appleMusicId: appleSong.id.rawValue,
            previewUrl: appleSong.previewAssets?.first?.url?.absoluteString,
            externalUrls: ["apple_music": "https://music.apple.com/us/song/\(appleSong.id.rawValue)"]
        )
    }
    
    private func convertToAppAlbum(_ album: MusicKit.Album) -> Album {
        Album(
            id: UUID(),
            title: album.title,
            artist: album.artistName,
            artworkUrl: album.artwork?.url(width: 300, height: 300)?.absoluteString ?? "",
            releaseDate: album.releaseDate,
            totalTracks: album.trackCount,
            genres: album.genreNames,
            createdAt: Date(),
            appleMusicId: album.id.rawValue,
            spotifyId: nil,
            previewUrl: nil,
            externalUrls: ["apple_music": "https://music.apple.com/us/album/\(album.id.rawValue)"]
        )
    }
} 