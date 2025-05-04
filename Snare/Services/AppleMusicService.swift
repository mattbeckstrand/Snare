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
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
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
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
    }
    
    /// Search for songs and convert them to app Song models
    /// - Parameters:
    ///   - query: The search term
    ///   - limit: Maximum number of results (default: 25)
    /// - Returns: Array of app Song models
    func searchSongs(query: String, limit: Int = 25) async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        var searchRequest = MusicCatalogSearchRequest(term: query, types: [MusicKit.Song.self])
        searchRequest.limit = limit
        let response = try await searchRequest.response()
        
        return response.songs.map { song in
            convertToAppSong(song)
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
} 