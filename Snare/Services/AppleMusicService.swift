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
            Album.self,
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
        let response = try await search(query: query, limit: limit)
        return response.songs.map { convertToAppSong($0) }
    }
    
    // MARK: - Recently Played
    
    /// Get the user's recently played items with detailed information
    /// - Parameter limit: Maximum number of items to return
    /// - Returns: Array of recently played songs with full details
    func getRecentlyPlayed(limit: Int = 50) async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        // Create a request for recently played songs
        var request = MusicRecentlyPlayedRequest<MusicKit.Song>()
        request.limit = limit
        
        do {
            let response = try await request.response()
            return response.items.map { song in
                convertToAppSong(song)
            }
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
    }
    
    /// Get detailed information about a specific song
    /// - Parameter id: The Apple Music ID of the song
    /// - Returns: Detailed song information
    func getSongDetails(id: MusicItemID) async throws -> Song {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        do {
            let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: id)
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
    
    // MARK: - Recommendations
    
    /// Get personalized music recommendations
    /// - Returns: Array of recommended songs
    func getRecommendations() async throws -> [Song] {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        do {
            let request = MusicPersonalRecommendationsRequest()
            let response = try await request.response()
            return response.recommendations.flatMap { recommendation in
                recommendation.items.compactMap { item in
                    if let song = item as? MusicKit.Song {
                        return convertToAppSong(song)
                    }
                    return nil
                }
            }
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
    }
    
    // MARK: - Playback
    
    /// Start playing a song
    /// - Parameter song: The song to play
    func playSong(_ song: MusicKit.Song) async throws {
        guard await authService.isAuthorized() else {
            throw AppleMusicError.notAuthorized
        }
        
        do {
            try await ApplicationMusicPlayer.shared.queue = [song]
            try await ApplicationMusicPlayer.shared.play()
        } catch {
            throw AppleMusicError.apiError(error.localizedDescription)
        }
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
    func convertToAppSong(_ appleSong: MusicKit.Song) -> Song {
        return Song(
            id: appleSong.id.rawValue,
            title: appleSong.title,
            artist: appleSong.artistName,
            album: appleSong.albumTitle ?? "",
            albumArtUrl: appleSong.artwork?.url(width: 300, height: 300)?.absoluteString ?? "",
            duration: appleSong.duration ?? 0,
            genre: appleSong.genreNames.first ?? "",
            releaseDate: appleSong.releaseDate ?? Date(),
            appleMusicID: appleSong.id.rawValue,
            spotifyID: nil
        )
    }
} 