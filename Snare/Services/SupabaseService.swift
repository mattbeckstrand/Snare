import Foundation
import Combine
import SwiftUI
import Supabase

// Remove all @_exported imports since we're using models from Models.swift directly
@MainActor
class SupabaseService {
    static let shared = SupabaseService()
    
    // Use environment configuration instead of hardcoded values
    private let supabaseUrl = AppConfig.shared.supabaseUrl
    private let supabaseKey = AppConfig.shared.supabaseAnonKey
    private let spotifyClientId = AppConfig.shared.spotifyClientId
    private let appleTeamId = AppConfig.shared.appleTeamId
    
    private let client: SupabaseClient
    
    public var useMockData: Bool = false
    
    private init() {
        let supabaseUrlString = AppConfig.shared.supabaseUrl
        let supabaseAnonKey = AppConfig.shared.supabaseAnonKey
        guard let supabaseUrl = URL(string: supabaseUrlString) else {
            fatalError("Supabase configuration missing")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: supabaseAnonKey)
    }
     
    // MARK: - User Profile
    
    // Placeholder: currentUser cannot be implemented until the correct session type is known
    var currentUser: UserAuth? {
        // TODO: Implement this once the correct session type is known
        return nil
    }
    
    func fetchCurrentUserProfile() -> AnyPublisher<User, Error> {
        // TODO: Implement this once the correct session type is known
        return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
            .eraseToAnyPublisher()
    }
    
    // MARK: - Music Listening
    
    func trackListening(entry: ListeningHistory) -> AnyPublisher<Void, Error> {
        // TODO: Implement this once the correct session type is known
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        
        do {
            request.httpBody = try encoder.encode(entry)
        } catch {
            return Fail(error: error).eraseToAnyPublisher()
        }
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map { _ in () }
            .mapError { $0 as Error }
            .eraseToAnyPublisher()
    }
    
    func fetchUserListeningHistory(userID: String) -> AnyPublisher<[ListeningHistory], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchFriendsListeningActivity() -> AnyPublisher<[ListeningHistory], Error> {
        // TODO: Implement this once the correct session type is known
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would use a JOIN query in actual Supabase
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["user_id": "TODO_USER_ID"]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    // MARK: - Genre and Trending
    
    func fetchTrendingSongs(genre: String? = nil, limit: Int = 20) -> AnyPublisher<[Song], Error> {
        let urlString = "\(supabaseUrl)/rest/v1/rpc/get_trending_songs"
        var body: [String: Any] = ["limit": limit]
        
        if let genre = genre {
            body["genre"] = genre
        }
        
        let url = URL(string: urlString)!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [Song].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchTrendingSongsAsync(genre: String? = nil, limit: Int = 20) async throws -> [Song] {
        let urlString = "\(supabaseUrl)/rest/v1/rpc/get_trending_songs"
        var body: [String: Any] = ["limit": limit]
        
        if let genre = genre {
            body["genre"] = genre
        }
        
        let url = URL(string: urlString)!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([Song].self, from: data)
    }
    
    
    func fetchUserProfile(userID: String) -> AnyPublisher<User, Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userID)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [User].self, decoder: JSONDecoder())
            .compactMap { $0.first }
            .eraseToAnyPublisher()
    }
    
    func fetchConversations() -> AnyPublisher<[Conversation], Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/conversations?participant_ids=cs.{\(AuthService.shared.session as! String)}&order=updated_at.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [Conversation].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchDirectMessages(conversationID: String) -> AnyPublisher<[DirectMessage], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/direct_messages?conversation_id=eq.\(conversationID)&order=timestamp.asc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [DirectMessage].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func sendDirectMessage(conversationID: String, content: String) -> AnyPublisher<Void, Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/direct_messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = [
            "conversation_id": conversationID,
            "sender_id": "TODO_USER_ID",
            "content": content,
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "is_read": false
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map { _ in () }
            .mapError { $0 as Error }
            .eraseToAnyPublisher()
    }
    
    func createOrGetConversation(withUserID otherUserID: String) -> AnyPublisher<Conversation, Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // First check if conversation exists
        let checkUrl = URL(string: "\(supabaseUrl)/rest/v1/conversations?participant_ids=cs.{\(AuthService.shared.session as! String),\(otherUserID)}")!
        var checkRequest = URLRequest(url: checkUrl)
        checkRequest.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        checkRequest.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: checkRequest)
            .map(\.data)
            .decode(type: [Conversation].self, decoder: JSONDecoder())
            .flatMap { conversations -> AnyPublisher<Conversation, Error> in
                if let existingConversation = conversations.first {
                    return Just(existingConversation)
                        .setFailureType(to: Error.self)
                        .eraseToAnyPublisher()
                } else {
                    // Create new conversation
                    let createUrl = URL(string: "\(self.supabaseUrl)/rest/v1/conversations")!
                    var createRequest = URLRequest(url: createUrl)
                    createRequest.httpMethod = "POST"
                    createRequest.addValue("application/json", forHTTPHeaderField: "Content-Type")
                    createRequest.addValue("Bearer \(self.supabaseKey)", forHTTPHeaderField: "Authorization")
                    createRequest.addValue(self.supabaseKey, forHTTPHeaderField: "apikey")
                    
                    let now = ISO8601DateFormatter().string(from: Date())
                    let body: [String: Any] = [
                        "participant_ids": ["TODO_PARTICIPANT_ID", otherUserID],
                        "updated_at": now,
                        "created_at": now
                    ]
                    createRequest.httpBody = try? JSONSerialization.data(withJSONObject: body)
                    
                    return URLSession.shared.dataTaskPublisher(for: createRequest)
                        .map(\.data)
                        .decode(type: Conversation.self, decoder: JSONDecoder())
                        .eraseToAnyPublisher()
                }
            }
            .eraseToAnyPublisher()
    }
    
    // MARK: - Music Platform Integration
    
    func fetchMusicPlatforms() -> AnyPublisher<[MusicPlatform], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/music_platforms?select=*&is_active=eq.true")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [MusicPlatform].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func connectToMusicPlatform(platformID: String, authCode: String) -> AnyPublisher<PlatformConnection, Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would typically call an edge function that handles the OAuth flow
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/connect_music_platform")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = [
            "user_id": "TODO_USER_ID",
            "platform_id": platformID,
            "auth_code": authCode
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: PlatformConnection.self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchUserPlatformConnections() -> AnyPublisher<[PlatformConnection], Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        let userIdString = AuthService.shared.session as! String
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?select=*,music_platforms(*)&user_id=eq.\(userIdString)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [PlatformConnection].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func updatePrimaryMusicPlatform(platformID: String) -> AnyPublisher<User, Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(AuthService.shared.session as! String)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["primary_music_platform": platformID]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .mapError { $0 as Error }
            .flatMap { _ -> AnyPublisher<User, Error> in 
                return self.fetchCurrentUserProfile() 
            }
            .eraseToAnyPublisher()
    }
    
    func syncMusicPlatformHistory() -> AnyPublisher<[ListeningHistory], Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would call a server function that handles syncing with music platform APIs
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/sync_music_platform_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["user_id": AuthService.shared.session as! String]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    // MARK: - Async Methods
    
    func trackListeningAsync(entry: ListeningHistory) async throws {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(entry)
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func fetchFriendsListeningActivityAsync() async throws -> [ListeningHistory] {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        // This would use a JOIN query in actual Supabase
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["user_id": AuthService.shared.session as! String]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistory].self, from: data)
    }
    
    func signOutAsync() async throws {
        let url = URL(string: "\(supabaseUrl)/auth/v1/logout")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let (_, _) = try await URLSession.shared.data(for: request)
        AuthService.shared.session = nil
    }
    
    enum SupabaseServiceError: Error {
        case profileNotFound
    }
    
    func fetchCurrentUserProfileAsync() async throws -> Profile {
        let userId = try await client.auth.session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userId)")!
        var request = URLRequest(url: url)
        let accessToken = AuthService.shared.session as? String ?? ""
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let profiles = try JSONDecoder().decode([Profile].self, from: data)
        guard let profile = profiles.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        return profile
    }
    
    func fetchUserListeningHistoryAsync(userID: String) async throws -> [ListeningHistory] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistory].self, from: data)
    }
    
    // MARK: - Song Operations
    
    /// Verifies if a song exists in the database by its unique identifier (apple_music_id, spotify_id, or id)
    func verifySongExists(song: Song) async throws -> Bool {
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            let response = try await client.database
                .from("songs")
                .select()
                .eq("apple_music_id", value: appleMusicId)
                .single()
                .execute()
            return response.value != nil
        } else if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            let response = try await client.database
                .from("songs")
                .select()
                .eq("spotify_id", value: spotifyId)
                .single()
                .execute()
            return response.value != nil
        } else {
            let response = try await client.database
                .from("songs")
                .select()
                .eq("id", value: song.id.uuidString)
                .single()
                .execute()
            return response.value != nil
        }
    }

    // Add a struct for song metadata (no playedAt)
    struct SongMetadata: Codable {
        let id: UUID
        let title: String
        let artist: String
        let album: String
        let albumArtUrl: String
        let duration: Double
        let genre: String?
        let releaseDate: Date?
        let createdAt: Date
        let spotifyId: String?
        let appleMusicId: String?
        let previewUrl: String?
        let externalUrls: [String: String]?
        
        enum CodingKeys: String, CodingKey {
            case id
            case title
            case artist
            case album
            case albumArtUrl = "album_art_url"
            case duration
            case genre
            case releaseDate = "release_date"
            case createdAt = "created_at"
            case spotifyId = "spotify_id"
            case appleMusicId = "apple_music_id"
            case previewUrl = "preview_url"
            case externalUrls = "external_urls"
        }
    }

    /// Upserts a song using the correct unique identifier and verifies storage
    func storeSong(_ song: Song) async throws {
        do {
            // Only upsert song metadata (no playedAt)
            let songMeta = SongMetadata(
                id: song.id,
                title: song.title,
                artist: song.artist,
                album: song.album,
                albumArtUrl: song.albumArtUrl,
                duration: song.duration,
                genre: song.genre,
                releaseDate: song.releaseDate,
                createdAt: song.createdAt,
                spotifyId: song.spotifyId,
                appleMusicId: song.appleMusicId,
                previewUrl: song.previewUrl,
                externalUrls: song.externalUrls
            )
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(songMeta)
            
            // Determine onConflict key
            var onConflictKey = "id"
            if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
                onConflictKey = "apple_music_id"
            } else if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
                onConflictKey = "spotify_id"
            }
            let response = try await client.database
                .from("songs")
                .upsert(songMeta, onConflict: onConflictKey)
                .select()
                .single()
                .execute()
            
            // Add a short delay to avoid race conditions
            try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
            // Verify if the song was actually stored
            let exists = try await verifySongExists(song: song)
            if !exists {
                throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Failed to verify song after storage"])
            }
        } catch {
            throw error
        }
    }
    
    func getRecentSongs(limit: Int = 50) async throws -> [Song] {
        // Fetch the current user's listening history, join with songs, and return Song objects
        guard let userId = AuthService.shared.session as? String else { return [] }
        let response = try await client.database
            .from("listening_history")
            .select("*, song(*)")
            .eq("user_id", value: userId)
            .order("timestamp", ascending: false)
            .limit(limit)
            .execute()
        
        // Parse the response to extract Song objects
        guard let rows = response.value as? [[String: Any]] else { 
            return []
        }
        
        var songs: [Song] = []
        for row in rows {
            if let songDict = row["song"] as? [String: Any] {
                
                // Extract required fields with default values if nil
                let idString = songDict["id"] as? String ?? UUID().uuidString
                let id = UUID(uuidString: idString) ?? UUID()
                let title = songDict["title"] as? String ?? "Unknown Title"
                let artist = songDict["artist"] as? String ?? "Unknown Artist"
                let album = songDict["album"] as? String ?? "Unknown Album"
                let albumArtUrl = songDict["album_art_url"] as? String ?? ""
                
                // Extract optional fields
                let duration = songDict["duration"] as? Double ?? 0
                let genre = songDict["genre"] as? String
                
                // Handle date fields safely
                let dateFormatter = ISO8601DateFormatter()
                var releaseDate: Date? = nil
                if let releaseDateString = songDict["release_date"] as? String {
                    releaseDate = dateFormatter.date(from: releaseDateString)
                }
                
                var createdAt = Date()
                if let createdAtString = songDict["created_at"] as? String {
                    createdAt = dateFormatter.date(from: createdAtString) ?? Date()
                }
                
                let spotifyId = songDict["spotify_id"] as? String
                let appleMusicId = songDict["apple_music_id"] as? String
                let previewUrl = songDict["preview_url"] as? String
                let externalUrls = songDict["external_urls"] as? [String: String]
                
                let song = Song(
                    id: id,
                    title: title,
                    artist: artist,
                    album: album,
                    albumArtUrl: albumArtUrl,
                    duration: duration,
                    genre: genre,
                    releaseDate: releaseDate,
                    createdAt: createdAt,
                    spotifyId: spotifyId,
                    appleMusicId: appleMusicId,
                    previewUrl: previewUrl,
                    externalUrls: externalUrls,
                    playedAt: nil
                )
                songs.append(song)
            }
        }
        
        return songs
    }
    
    func getSongsInDateRange(startDate: Date, endDate: Date) async throws -> [Song] {
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // with a date range filter
        return []
    }
    
    func getSongsByArtist(_ artist: String) async throws -> [Song] {
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // filtered by artist name
        return []
    }
    
    func getSongsByAlbum(_ album: String) async throws -> [Song] {
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // filtered by album name
        return []
    }
    
    // MARK: - Platform Connections
    
    func fetchPlatformConnectionsAsync() async throws -> [PlatformConnection] {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        let userIdString = AuthService.shared.session as! String
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?user_id=eq.\(userIdString)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([PlatformConnection].self, from: data)
    }
    
    func getFavoriteSongs() async throws -> [Song] {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "song")

        var songs: [Song] = []
        for favorite in favorites {
            var albumArtUrl: String = ""
            var title: String = ""
            var artist: String = ""
            var album: String = ""
            if let metadataString = favorite.itemMetadata,
               let metadataData = metadataString.data(using: .utf8),
               let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
                albumArtUrl = metadata["albumArtUrl"] as? String ?? ""
                title = metadata["title"] as? String ?? ""
                artist = metadata["artist"] as? String ?? ""
                album = metadata["album"] as? String ?? ""
            }
            if title.isEmpty { title = favorite.title ?? "" }
            if artist.isEmpty { artist = favorite.artist ?? "" }
            if album.isEmpty { album = favorite.album ?? "" }
            let id = UUID(uuidString: favorite.itemId) ?? UUID()
            print("[DEBUG] Song: \(title), albumArtUrl: \(albumArtUrl)")
            let song = Song(
                id: id,
                title: title,
                artist: artist,
                album: album,
                albumArtUrl: albumArtUrl,
                duration: 0,
                genre: nil,
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil
            )
            songs.append(song)
        }
        print("[DEBUG] Total favorite songs: \(songs.count)")
        return songs
    }
    
    func getFavoriteAlbums() async throws -> [Album] {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await fetchFavorites(userId: userId, itemType: "album")

        var albums: [Album] = []
        for favorite in favorites {
            var artworkUrl: String = ""
            var title: String = ""
            var artist: String = ""
            if let metadataString = favorite.itemMetadata,
               let metadataData = metadataString.data(using: .utf8),
               let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
                artworkUrl = metadata["artworkUrl"] as? String ?? ""
                title = metadata["title"] as? String ?? ""
                artist = metadata["artist"] as? String ?? ""
            }
            if title.isEmpty { title = favorite.title ?? "" }
            if artist.isEmpty { artist = favorite.artist ?? "" }
            let id = UUID()
            print("[DEBUG] Album: \(title), artworkUrl: \(artworkUrl)")
            let album = Album(
                id: id,
                title: title,
                artist: artist,
                artworkUrl: artworkUrl,
                releaseDate: nil,
                totalTracks: nil,
                genres: nil,
                createdAt: Date(),
                appleMusicId: nil,
                spotifyId: nil,
                previewUrl: nil,
                externalUrls: nil
            )
            albums.append(album)
        }
        print("[DEBUG] Total favorite albums: \(albums.count)")
        return albums
    }
    
    func getFavoriteArtists(for userId: UUID) async throws -> [String] {
        let query = client.database
            .from("user_favorites")
            .select("item_id")
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
        let favorites: [UserFavorite] = try await query.execute().value
        
        // For artists, item_id contains the artist name
        return favorites.map { $0.itemId }
    }
    
    struct UserFavoriteInsert: Encodable {
        let id: String
        let user_id: String
        let item_type: String
        let item_id: String
        let display_order: Int
        let created_at: String
        let item_metadata: String?
        let review: String?
    }

    func addFavoriteSong(_ song: Song) async throws {
        let userId = try await client.auth.session.user.id

        // Ensure the song exists in the songs table (as before)
        let songQuery = client.database
            .from("songs")
            .select("id")
            .eq("id", value: song.id.uuidString)
        let existingSongs: [Song] = try await songQuery.execute().value

        if existingSongs.isEmpty {
            try await client.database
                .from("songs")
                .insert(song)
                .execute()
        }

        // Prepare metadata
        let metadata: [String: Any] = [
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Add to favorites with metadata using struct
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: song.id.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: nil
        )

        try await client.database
            .from("user_favorites")
            .insert(favorite)
            .execute()
    }
    
    func addFavoriteAlbum(_ album: Album) async throws {
        let userId = try await client.auth.session.user.id

        // Prepare metadata
        let metadata: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)

        // Use consistent album identifier
        let albumIdentifier = try createAlbumIdentifier(album)

        // Add to favorites with metadata using struct
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumIdentifier,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: nil
        )

        try await client.database
            .from("user_favorites")
            .insert(favorite)
            .execute()
    }
    
    func addFavoriteArtist(_ artist: String) async throws {
        let userId = try await client.auth.session.user.id
        
        let favorite = UserFavorite(
            id: UUID().uuidString,
            userId: userId.uuidString,
            itemType: "artist",
            itemId: artist,
            displayOrder: 0,
            createdAt: Date(),
            itemMetadata: nil,
            title: nil,
            artist: nil,
            album: nil,
            review: nil
        )
        
        try await client.database
            .from("user_favorites")
            .insert(favorite)
            .execute()
    }
    
    func removeFavoriteSong(_ song: Song) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database
            .from("user_favorites")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: song.id.uuidString)
            .execute()
    }
    
    func removeFavoriteAlbum(_ album: Album) async throws {
        let userId = try await client.auth.session.user.id
        
        // Use consistent album identifier
        let albumIdentifier = try createAlbumIdentifier(album)
        
        try await client.database
            .from("user_favorites")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumIdentifier)
            .execute()
    }
    
    func removeFavoriteArtist(_ artist: String) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database
            .from("user_favorites")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .execute()
    }
    
    func uploadProfileImage(_ image: UIImage) async throws -> String {
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            throw NSError(domain: "SupabaseService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Failed to convert image to data"])
        }
        
        let fileName = "\(UUID().uuidString).jpg"
        let path = "profile_images/\(fileName)"
        
        try await client.storage
            .from("profile-images")
            .upload(
                path: path,
                file: imageData,
                options: FileOptions(contentType: "image/jpeg")
            )
        
        let url = try client.storage
            .from("profile-images")
            .getPublicURL(path: path)
        
        return url.absoluteString
    }
    
    // MARK: - Profile Operations
    
    func fetchProfile(userId: String) async throws -> Profile {
        guard let accessToken = await SpotifyAuthService.shared.getAccessToken() else {
            throw AuthError.notAuthenticated
        }
        
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .execute()
            .value
        
        guard let profile = response.first else {
            throw AuthError.profileNotFound
        }
        
        return profile
    }
    
    func updateProfile(_ profile: Profile) async throws {
        // If profile.id is String, use it directly. If UUID, use .uuidString
        let idString: String
        if let uuid = profile.id as? UUID {
            idString = uuid.uuidString
        } else {
            idString = String(describing: profile.id)
        }
        // Use a struct for update to conform to Encodable
        struct ProfileUpdate: Encodable {
            let id: String
            let username: String?
            let display_name: String?
            let bio: String?
            let avatar_url: String?
            let favorite_genre: String?
            let favorite_artist: String?
            let favorite_album: String?
            let favorite_song: String?
        }
        let profileData = ProfileUpdate(
            id: idString,
            username: profile.username,
            display_name: profile.displayName,
            bio: profile.bio,
            avatar_url: profile.avatarURL,
            favorite_genre: profile.favoriteGenre,
            favorite_artist: profile.favoriteArtist,
            favorite_album: profile.favoriteAlbum,
            favorite_song: profile.favoriteSong
        )
        do {
            let response: [Profile] = try await client.database
                .from("profiles")
                .update(profileData)
                .eq("id", value: idString)
                .execute()
                .value
        }
    }
    
    // MARK: - Platform Connection Operations
    
    func savePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client.database
            .from("platform_connections")
            .insert(connection)
            .execute()
    }
    
    func fetchPlatformConnections(userId: UUID) async throws -> [PlatformConnection] {
        return try await client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .eq("is_active", value: true)
            .execute()
            .value
    }
    
    func updatePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client.database
            .from("platform_connections")
            .update(connection)
            .eq("id", value: connection.id)
            .execute()
    }
    
    // MARK: - Favorites Operations
    
    func addFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        let favorite = UserFavorite(
            id: UUID().uuidString,
            userId: userId.uuidString,
            itemType: itemType,
            itemId: itemId.uuidString,
            displayOrder: 0,
            createdAt: Date(),
            itemMetadata: nil,
            title: nil,
            artist: nil,
            album: nil,
            review: nil
        )
        try await client.database
            .from("user_favorites")
            .insert(favorite)
            .execute()
    }
    
    func removeFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        try await client.database
            .from("user_favorites")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: itemType)
            .eq("item_id", value: itemId.uuidString)
            .execute()
    }
    
    func fetchFavorites(userId: UUID, itemType: String) async throws -> [UserFavorite] {
        return try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: itemType)
            .order("display_order", ascending: true)
            .execute()
            .value
    }
    
    // MARK: - Listening History Operations
    
    func saveListeningHistory<T: Codable>(_ history: T) async throws {
        try await client.database
            .from("listening_history")
            .insert(history)
            .execute()
    }
    
    func fetchListeningHistory(userId: UUID, limit: Int = 50) async throws -> [ListeningHistory] {
        return try await client.database
            .from("listening_history")
            .select("*, song(*), platform(*)")
            .eq("user_id", value: userId.uuidString)
            .order("timestamp", ascending: false)
            .limit(limit)
            .execute()
            .value
    }
    
    // MARK: - Song Operations
    
    func fetchSong(id: UUID) async throws -> Song {
        return try await client.database
            .from("songs")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }
    
    // Update user profile with bio, avatarUrl, and websiteLinks
    struct UserProfileUpdate: Encodable {
        let bio: String
        let avatar_url: String?
        let website_links: [String]
    }

    func updateUserProfileWithLinks(bio: String, avatarUrl: String?, websiteLinks: [String]) async throws {
        let userIdString = try await client.auth.session.user.id
        let updateStruct = UserProfileUpdate(bio: bio, avatar_url: avatarUrl, website_links: websiteLinks)
        let query = try client.database
            .from("profiles")
            .update(updateStruct)
            .eq("id", value: userIdString)
        try await query.execute()
    }
    
    // Fetch comments for a profile
    func fetchProfileComments(profileId: UUID) async throws -> [ProfileComment] {
        let query = client.database
            .from("profile_comments")
            .select("*")
            .eq("profile_id", value: profileId.uuidString)
            .order("created_at", ascending: false)
        return try await query.execute().value
    }

    // Add a comment to a profile
    struct ProfileCommentInsert: Encodable {
        let profile_id: String
        let author_id: String
        let content: String
    }

    func addProfileComment(profileId: UUID, content: String) async throws {
        let authorId = try await client.auth.session.user.id
        let comment = ProfileCommentInsert(
            profile_id: profileId.uuidString,
            author_id: authorId.uuidString,
            content: content
        )
        try await client.database
            .from("profile_comments")
            .insert(comment)
            .execute()
    }

    // Delete a comment (if current user is the author)
    func deleteProfileComment(commentId: UUID) async throws {
        try await client.database
            .from("profile_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .execute()
    }

    struct FavoriteArtistInsert: Encodable {
        let user_id: String
        let artist: String
    }

    // Fetch the user's primary music platform
    func getPrimaryMusicPlatform() async throws -> MusicPlatform? {
        let user = try await fetchCurrentUserProfileAsync()
        guard let platformID = user.provider else { return nil }
        let url = URL(string: "\(supabaseUrl)/rest/v1/music_platforms?id=eq.\(platformID)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let platforms = try JSONDecoder().decode([MusicPlatform].self, from: data)
        return platforms.first
    }

    // Search users by username or display name
    func searchUsers(query: String) async throws -> [User] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?or=(username.ilike.*\(encodedQuery)*,display_name.ilike.*\(encodedQuery)*)&select=*")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([User].self, from: data)
    }

    // Send a friend request to another user
    func sendFriendRequest(to userId: UUID) async throws {
        let currentUserId = try await client.auth.session.user.id
        let body: [String: Any] = [
            "user_id": currentUserId.uuidString,
            "friend_id": userId.uuidString,
            "status": "pending"
        ]
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode < 300 else {
            throw NSError(domain: "SupabaseService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to send friend request"])
        }
    }

    // Get friend status for a user: 'friends', 'requested', or 'none'
    func getFriendStatus(for userId: UUID) async throws -> String {
        let currentUserId = try await client.auth.session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends?or=(and(user_id.eq.\(currentUserId.uuidString),friend_id.eq.\(userId.uuidString)),and(user_id.eq.\(userId.uuidString),friend_id.eq.\(currentUserId.uuidString)))")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let results = try JSONSerialization.jsonObject(with: data, options: []) as? [[String: Any]] ?? []
        if let row = results.first, let status = row["status"] as? String {
            if status == "accepted" { return "friends" }
            if status == "pending" {
                // If current user sent the request, show 'requested', else show 'none'
                if (row["user_id"] as? String) == currentUserId.uuidString {
                    return "requested"
                } else {
                    return "none" // incoming request, not shown as requested
                }
            }
        }
        return "none"
    }

    // Create a new profile in the database
    func createProfile(_ profile: Profile) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(profile)
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = data
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode < 300 else {
            throw NSError(domain: "SupabaseService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to create profile"])
        }
    }

    // Helper to get the current authenticated user's UUID
    func getCurrentUserId() async throws -> UUID {
        guard let userId = try await client.auth.session.user.id as? UUID else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        return userId
    }

    func testProfileFetch() async throws {
        guard let accessToken = await SpotifyAuthService.shared.getAccessToken() else {
            throw AuthError.notAuthenticated
        }
        
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .execute()
            .value
        
        // Test successful
    }

    // Check if a username is already taken
    func isUsernameTaken(_ username: String) async throws -> Bool {
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?username=eq.\(username)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let profiles = try JSONDecoder().decode([Profile].self, from: data)
        return !profiles.isEmpty
    }

    // MARK: - Listening Stats

    // Fetch top songs for a user since a given date
    func getTopSongs(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [SongWithPlays] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_top_songs")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        var body: [String: Any] = [
            "p_user_id": userId,
            "p_limit": limit
        ]
        if let since = since {
            let formatter = ISO8601DateFormatter()
            body["p_since"] = formatter.string(from: since)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        // DEBUG: Print raw JSON response
        if let jsonString = String(data: data, encoding: .utf8) {
            print("[DEBUG] getTopSongs raw response: \(jsonString)")
        }
        let rows = try JSONDecoder().decode([SongWithPlays].self, from: data)
        return rows
    }

    // Fetch top albums for a user since a given date
    func getTopAlbums(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [AlbumWithPlays] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_top_albums")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        var body: [String: Any] = [
            "p_user_id": userId,
            "p_limit": limit
        ]
        if let since = since {
            let formatter = ISO8601DateFormatter()
            body["p_since"] = formatter.string(from: since)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        // DEBUG: Print raw JSON response
        if let jsonString = String(data: data, encoding: .utf8) {
            print("[DEBUG] getTopAlbums raw response: \(jsonString)")
        }
        let rows = try JSONDecoder().decode([AlbumWithPlays].self, from: data)
        return rows
    }

    // Fetch top artists for a user since a given date
    func getTopArtists(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [ArtistWithPlays] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_top_artists")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        var body: [String: Any] = [
            "p_user_id": userId,
            "p_limit": limit
        ]
        if let since = since {
            let formatter = ISO8601DateFormatter()
            body["p_since"] = formatter.string(from: since)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        // DEBUG: Print raw JSON response
        if let jsonString = String(data: data, encoding: .utf8) {
            print("[DEBUG] getTopArtists raw response: \(jsonString)")
        }
        let rows = try JSONDecoder().decode([ArtistWithPlays].self, from: data)
        return rows
    }

    /// Checks if a listening history entry exists for a given user, song, and timestamp
    func listeningHistoryExists(userId: String, songId: UUID, timestamp: Date) async throws -> Bool {
        let isoFormatter = ISO8601DateFormatter()
        let timestampString = isoFormatter.string(from: timestamp)
        let response = try await client.database
            .from("listening_history")
            .select()
            .eq("user_id", value: userId)
            .eq("song_id", value: songId.uuidString)
            .eq("timestamp", value: timestampString)
            .execute()
        return !((response.value as? [[String: Any]])?.isEmpty ?? true)
    }

    /// Checks if a listening history entry exists for a given external_reference
    func listeningHistoryExternalReferenceExists(externalReference: String) async throws -> Bool {
        let response = try await client.database
            .from("listening_history")
            .select()
            .eq("external_reference", value: externalReference)
            .execute()
        return !((response.value as? [[String: Any]])?.isEmpty ?? true)
    }
    
    /// Get recent plays of a song within a time window
    /// - Parameters:
    ///   - songId: The ID of the song to check
    ///   - userId: The ID of the user
    ///   - withinSeconds: The time window in seconds to check for recent plays
    /// - Returns: Array of listening history entries
    func getRecentPlaysForSong(songId: String, userId: String, withinSeconds: Int) async throws -> [ListeningHistory] {
        let now = Date()
        let cutoffTime = now.addingTimeInterval(-Double(withinSeconds))
        
        let response = try await client.database
            .from("listening_history")
            .select()
            .eq("song_id", value: songId)
            .eq("user_id", value: userId)
            .gte("timestamp", value: cutoffTime)
            .execute()
        
        // Safely handle the response data
        guard let responseData = response.value as? [[String: Any]] else {
            return []
        }
        
        // Convert the response data to JSON data
        let jsonData = try JSONSerialization.data(withJSONObject: responseData)
        
        // Decode the JSON data into ListeningHistory objects
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([ListeningHistory].self, from: jsonData)
    }

    // Fetch all friends for the current user (accepted status)
    func fetchFriendsAsync() async throws -> [User] {
        let currentUserId = try await client.auth.session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/friends?or=(user_id.eq.\(currentUserId.uuidString),friend_id.eq.\(currentUserId.uuidString))&status=eq.accepted")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: request)
        let friendRows = try JSONSerialization.jsonObject(with: data, options: []) as? [[String: Any]] ?? []
        var friendIds: [String] = []
        for row in friendRows {
            if let userId = row["user_id"] as? String, userId != currentUserId.uuidString {
                friendIds.append(userId)
            }
            if let friendId = row["friend_id"] as? String, friendId != currentUserId.uuidString {
                friendIds.append(friendId)
            }
        }
        if friendIds.isEmpty { return [] }
        // Fetch user profiles for these IDs
        let idsString = friendIds.map { "'\($0)'" }.joined(separator: ",")
        let profilesUrl = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=in.(\(idsString))")!
        var profilesRequest = URLRequest(url: profilesUrl)
        profilesRequest.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        profilesRequest.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let (profilesData, _) = try await URLSession.shared.data(for: profilesRequest)
        return try JSONDecoder().decode([User].self, from: profilesData)
    }

    // MARK: - Profile Comments
    
    struct ProfileComment: Identifiable, Codable, Hashable {
        let id: UUID
        let profileId: UUID
        let authorId: UUID
        let content: String
        let createdAt: Date
    }

    func getPlatformConnections() async throws -> [PlatformConnection] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userIdString)
        return try await query.execute().value
    }

    // MARK: - Friends and Social
    
    func fetchFriends() -> AnyPublisher<[User], Error> {
        // TODO: Implement this once the correct session type is known
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["user_id": "TODO_USER_ID"]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [User].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }

    // MARK: - Review Operations
    
    // Helper method to create consistent album identifier
    private func createAlbumIdentifier(_ album: Album) throws -> String {
        // Use only essential fields that uniquely identify an album
        let albumData: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl
        ]
        
        let jsonData = try JSONSerialization.data(withJSONObject: albumData)
        guard let jsonString = String(data: jsonData, encoding: .utf8) else {
            throw NSError(domain: "SupabaseService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Failed to serialize album data"])
        }
        
        print("[DEBUG] Created album identifier for '\(album.title)' by '\(album.artist)': \(jsonString)")
        return jsonString
    }
    
    func updateSongReview(_ song: Song, review: String) async throws {
        let userId = try await client.auth.session.user.id
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use upsert to create or update the favorite with review
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: song.id.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: review
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func updateAlbumReview(_ album: Album, review: String) async throws {
        let userId = try await client.auth.session.user.id
        
        // Prepare metadata
        let metadata: [String: Any] = [
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Use consistent album identifier
        let albumIdentifier = try createAlbumIdentifier(album)
        
        print("[DEBUG] Updating album review with identifier: \(albumIdentifier)")
        
        // Use upsert to create or update the favorite with review
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: albumIdentifier,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            review: review
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
        
        print("[DEBUG] Successfully updated album review")
    }
    
    func updateArtistReview(_ artist: String, review: String) async throws {
        let userId = try await client.auth.session.user.id
        
        // Use upsert to create or update the favorite with review
        let favorite = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: nil,
            review: review
        )
        
        try await client.database
            .from("user_favorites")
            .upsert(favorite, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    func getSongReview(_ song: Song) async throws -> String? {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: song.id.uuidString)
            .execute()
            .value
        
        return favorites.first?.review
    }
    
    func getAlbumReview(_ album: Album) async throws -> String? {
        let userId = try await client.auth.session.user.id
        
        // Use consistent album identifier
        let albumIdentifier = try createAlbumIdentifier(album)
        
        print("[DEBUG] Looking for album review with identifier: \(albumIdentifier)")
        
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: albumIdentifier)
            .execute()
            .value
        
        let review = favorites.first?.review
        print("[DEBUG] Found \(favorites.count) album favorites, review: \(review ?? "nil")")
        
        return review
    }
    
    func getArtistReview(_ artist: String) async throws -> String? {
        let userId = try await client.auth.session.user.id
        let favorites: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .execute()
            .value
        
        return favorites.first?.review
    }
}

struct FavoriteSongRecord: Codable {
    let id: String
    let userId: String
    let songId: String
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let appleMusicId: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case songId = "song_id"
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case appleMusicId = "apple_music_id"
    }
}

struct SongMonthlyStat: Decodable, Identifiable {
    let id = UUID()
    let userId: String
    let username: String?
    let songId: String
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let month: String // ISO8601 string
    let playCount: Int

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case username
        case songId = "song_id"
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case month
        case playCount = "play_count"
    }
}

extension SupabaseService {
    func fetchUserSongStatsByMonth(userId: String) async throws -> [SongMonthlyStat] {
        let response = try await client
            .rpc("get_user_song_stats_by_month", params: ["user_id": userId])
            .execute()
        let data = try JSONSerialization.data(withJSONObject: response.value as Any)
        return try JSONDecoder().decode([SongMonthlyStat].self, from: data)
    }
}

// Helper to wrap Encodable for type-erased encoding
struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void
    init(_ encodable: Encodable) {
        self._encode = encodable.encode
    }
    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}

enum DatabaseError: Error {
    case updateFailed(String)
}

extension Date {
    var iso8601String: String {
        ISO8601DateFormatter().string(from: self)
    }
}
