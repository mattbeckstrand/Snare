import Foundation
import Combine
import MusicKit

class ListeningHistoryService {
    static let shared = ListeningHistoryService()
    
    private let supabaseService = SupabaseService.shared
    private let spotifyService = SpotifyAuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    private init() {}
    
    // Sync both Spotify and Apple Music history
    func syncAllPlatforms() -> AnyPublisher<Void, Error> {
        Publishers.Zip(
            syncSpotifyHistory(),
            syncAppleMusicHistory()
        )
        .map { _ in () }
        .eraseToAnyPublisher()
    }
    
    // Sync Spotify listening history
    func syncSpotifyHistory() -> AnyPublisher<Void, Error> {
        guard let tokens = spotifyService.getTokens() else {
            return Fail(error: NSError(domain: "ListeningHistoryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated with Spotify"]))
                .eraseToAnyPublisher()
        }
        
        // Get recently played tracks from Spotify
        let url = URL(string: "https://api.spotify.com/v1/me/player/recently-played?limit=50")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(tokens.accessToken)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: SpotifyRecentlyPlayedResponse.self, decoder: JSONDecoder())
            .flatMap { response -> AnyPublisher<Void, Error> in
                let entries = response.items.map { item in
                    let song = Song(
                        id: UUID().uuidString,
                        title: item.track.name,
                        artist: item.track.artists.first?.name ?? "Unknown Artist",
                        album: item.track.album.name,
                        albumArtUrl: item.track.album.images.first?.url ?? "",
                        duration: Double(item.track.durationMs) / 1000.0,
                        genre: "", // Spotify API doesn't provide genre in this endpoint
                        releaseDate: Date(), // Need to fetch this separately
                        appleMusicID: nil,
                        spotifyID: item.track.id
                    )
                    
                    return ListeningHistoryEntry(
                        id: UUID().uuidString,
                        userID: self.supabaseService.getCurrentSession()?.user.id ?? "",
                        songID: song.id,
                        platformID: "spotify",
                        timestamp: ISO8601DateFormatter().date(from: item.playedAt) ?? Date(),
                        durationSeconds: Int(item.track.durationMs / 1000),
                        source: .imported,
                        externalReference: item.track.id,
                        user: nil,
                        song: song,
                        platform: MusicPlatform.spotify
                    )
                }
                
                // Save entries to Supabase
                return self.saveListeningHistory(entries: entries)
            }
            .eraseToAnyPublisher()
    }
    
    // Sync Apple Music listening history
    func syncAppleMusicHistory() -> AnyPublisher<Void, Error> {
        Future { promise in
            Task {
                do {
                    let status = try await MusicAuthorization.request()
                    guard status == .authorized else {
                        promise(.failure(NSError(domain: "ListeningHistoryService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authorized for Apple Music"])))
                        return
                    }
                    
                    // Get recently played items
                    var request = MusicRecentlyPlayedRequest<MusicKit.Song>()
                    request.limit = 50
                    
                    let response = try await request.response()
                    let entries = try await response.items.compactMap { track -> ListeningHistoryEntry? in
                        let song = Song(
                            id: UUID().uuidString,
                            title: track.title,
                            artist: track.artistName,
                            album: track.albumTitle ?? "",
                            albumArtUrl: track.artwork?.url(width: 300, height: 300)?.absoluteString ?? "",
                            duration: track.duration ?? 0,
                            genre: track.genreNames.first ?? "",
                            releaseDate: track.releaseDate ?? Date(),
                            appleMusicID: track.id.rawValue,
                            spotifyID: nil
                        )
                        
                        return ListeningHistoryEntry(
                            id: UUID().uuidString,
                            userID: self.supabaseService.getCurrentSession()?.user.id ?? "",
                            songID: song.id,
                            platformID: "apple_music",
                            timestamp: Date(), // Apple Music doesn't provide exact play time in this case
                            durationSeconds: Int(track.duration ?? 0),
                            source: .imported,
                            externalReference: track.id.rawValue,
                            user: nil,
                            song: song,
                            platform: MusicPlatform.appleMusic
                        )
                    }
                    
                    // Save entries to Supabase
                    try await self.saveListeningHistoryAsync(entries: entries)
                    promise(.success(()))
                } catch {
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }
    
    // Save listening history to Supabase
    private func saveListeningHistory(entries: [ListeningHistoryEntry]) -> AnyPublisher<Void, Error> {
        // In a real app, you would batch these and handle conflicts
        let saves = entries.map { entry in
            supabaseService.trackListening(songID: entry.songID)
        }
        
        return Publishers.MergeMany(saves)
            .collect()
            .map { _ in () }
            .eraseToAnyPublisher()
    }
    
    private func saveListeningHistoryAsync(entries: [ListeningHistoryEntry]) async throws {
        // In a real app, you would batch these and handle conflicts
        for entry in entries {
            _ = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                var cancellable: AnyCancellable?
                cancellable = supabaseService.trackListening(songID: entry.songID)
                    .sink(
                        receiveCompletion: { completion in
                            switch completion {
                            case .finished:
                                continuation.resume()
                            case .failure(let error):
                                continuation.resume(throwing: error)
                            }
                            cancellable?.cancel()
                        },
                        receiveValue: { _ in }
                    )
            }
        }
    }
}

// MARK: - Spotify API Response Types

struct SpotifyRecentlyPlayedResponse: Codable {
    let items: [SpotifyPlayHistoryObject]
}

struct SpotifyPlayHistoryObject: Codable {
    let track: SpotifyTrackObject
    let playedAt: String
    
    enum CodingKeys: String, CodingKey {
        case track
        case playedAt = "played_at"
    }
}

struct SpotifyTrackObject: Codable {
    let id: String
    let name: String
    let durationMs: Int
    let artists: [SpotifyArtistObject]
    let album: SpotifyAlbumObject
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case durationMs = "duration_ms"
        case artists
        case album
    }
}

struct SpotifyArtistObject: Codable {
    let id: String
    let name: String
}

struct SpotifyAlbumObject: Codable {
    let id: String
    let name: String
    let images: [SpotifyImageObject]
}

struct SpotifyImageObject: Codable {
    let url: String
    let width: Int?
    let height: Int?
} 
