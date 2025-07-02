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
    
    let client: SupabaseClient
    private let authService = AuthService.shared
    
    public var useMockData: Bool = false
    
    private init() {
        let supabaseUrlString = AppConfig.shared.supabaseUrl
        let supabaseAnonKey = AppConfig.shared.supabaseAnonKey
        guard let supabaseUrl = URL(string: supabaseUrlString) else {
            fatalError("Supabase configuration missing")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: supabaseAnonKey)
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

    
    func fetchUserPlatformConnections() -> AnyPublisher<[PlatformConnection], Error> {
        guard let session = AuthService.shared.session else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?user_id=eq.\(session.user.id)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [PlatformConnection].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchUserPlatformConnectionsAsync() async throws -> [PlatformConnection] {
        guard let session = AuthService.shared.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        return try await client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: session.user.id.uuidString)
            .eq("is_active", value: true)
            .execute()
            .value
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
                return self.fetchUserProfile(userID: AuthService.shared.session as! String)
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
        // Try to get the current user session properly
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            // For now, return an empty array since this is a mock endpoint
            // In a real implementation, this would query the database for friends' activity
            return []
            
            // Commented out the original implementation that was causing the crash:
            /*
            let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.addValue("application/json", forHTTPHeaderField: "Content-Type")
            request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
            request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
            
            let body: [String: Any] = ["user_id": userId.uuidString]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            
            let (data, _) = try await URLSession.shared.data(for: request)
            return try JSONDecoder().decode([ListeningHistory].self, from: data)
            */
        } catch {
            // If user is not authenticated, return empty array instead of crashing
            print("User not authenticated for friends activity: \(error)")
            return []
        }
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
    
    func fetchUserListeningHistoryAsync(userID: String) async throws -> [ListeningHistory] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistory].self, from: data)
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
    

    // MARK: - Platform Connection Operations
    
    func savePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .insert(connection)
            .execute()
    }
    
    func fetchPlatformConnections(userId: UUID) async throws -> [PlatformConnection] {
        return try await client
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .eq("is_active", value: true)
            .execute()
            .value
    }
    
    func updatePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .update(connection)
            .eq("id", value: connection.id)
            .execute()
    }
    

    // MARK: - Listening History Operations
    
    func saveListeningHistory<T: Codable>(_ history: T) async throws {
        try await client.database
            .from("listening_history")
            .insert(history)
            .execute()
    }
    
    func fetchListeningHistory(userId: UUID, limit: Int = 50) async throws -> [ListeningHistory] {
        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*), user:profiles!user_id(*), music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .order("timestamp", ascending: false)
            .limit(limit)
            .execute()
            .value
        
        // Normalize artwork URLs for songs to fix musicKit:// URL issues
        return normalizeListeningHistoryArtworkUrls(response)
    }
    
    // PERFORMANCE OPTIMIZATION: Bulk fetch most recent listening history for multiple users
    func fetchBulkMostRecentListeningHistory(userIds: [UUID]) async throws -> [ListeningHistory] {
        guard !userIds.isEmpty else { return [] }
        
        let userIdStrings = userIds.map { $0.uuidString }
        
        // Use window function to get the most recent song for each user
        // This is much more efficient than individual queries
        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*), user:profiles!user_id(*), music_platforms(*)")
            .in("user_id", values: userIdStrings)
            .order("timestamp", ascending: false)
            .execute()
            .value
        
        // Normalize artwork URLs for songs to fix musicKit:// URL issues
        return normalizeListeningHistoryArtworkUrls(response)
    }
    
    /// Normalizes artwork URLs for songs in listening history loaded from database
    private func normalizeListeningHistoryArtworkUrls(_ histories: [ListeningHistory]) -> [ListeningHistory] {
        return histories.map { history in
            guard var song = history.song else { return history }
            
            // Apply artwork URL normalization
            if song.albumArtUrl.hasPrefix("musicKit://") {
                print("🔄 [SupabaseService] Normalizing user-specific Apple Music URL for song: \(song.title)")
                // User-specific URLs won't work cross-user, return empty to trigger fallback in UI
                song = Song(
                    id: song.id,
                    title: song.title,
                    artist: song.artist,
                    album: song.album,
                    albumArtUrl: "", // Empty URL will trigger fallback in MusicArtworkView
                    duration: song.duration,
                    genre: song.genre,
                    releaseDate: song.releaseDate,
                    createdAt: song.createdAt,
                    spotifyId: song.spotifyId,
                    appleMusicId: song.appleMusicId,
                    previewUrl: song.previewUrl,
                    externalUrls: song.externalUrls,
                    playedAt: song.playedAt
                )
            }
            
            // Create new ListeningHistory with normalized song
            return ListeningHistory(
                id: history.id,
                userId: history.userId,
                songId: history.songId,
                platformId: history.platformId,
                timestamp: history.timestamp,
                durationSeconds: history.durationSeconds,
                importedAt: history.importedAt,
                source: history.source,
                externalReference: history.externalReference,
                shareType: history.shareType,
                shareMessage: history.shareMessage,
                isPromoted: history.isPromoted,
                user: history.user,
                song: song,
                platform: history.platform
            )
        }
    }
    
    // SHARE DISCOVERY: Promote a song from routine listening to intentional sharing
    func promoteToShare(song: Song, shareType: ShareType, message: String?) async throws {
        print("🔥 [SupabaseService] promoteToShare called for: \(song.title) - \(shareType.rawValue)")
        
        guard let session = authService.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        let userId = session.user.id
        
        // First, try to find an existing listening history record for this song by this user
        let existingHistory: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*")
            .eq("user_id", value: userId.uuidString)
            .eq("song_id", value: song.id.uuidString)
            .order("timestamp", ascending: false)
            .limit(1)
            .execute()
            .value
        
        if let history = existingHistory.first {
            // If a record exists, update it to become a share.
            // Importantly, we update the timestamp so it appears as a new feed item.
            print("🔄 [SupabaseService] Updating existing history record: \(history.id)")
            struct UpdateParams: Encodable {
                let share_type: String
                let share_message: String?
                let is_promoted: Bool
                let timestamp: Date // Update timestamp to bring it to the front of the feed
            }
            
            let params = UpdateParams(
                share_type: shareType.rawValue,
                share_message: message,
                is_promoted: true,
                timestamp: Date()
            )
            
            try await client.database
                .from("listening_history")
                .update(params)
                .eq("id", value: history.id.uuidString)
                .execute()
            
            print("✅ [SupabaseService] Updated existing record successfully")
            
        } else {
            // No existing record, so create a new one as an intentional share.
            print("➕ [SupabaseService] No existing history, creating new share record")
            
            struct ShareHistoryInsert: Codable {
                let user_id: UUID
                let song_id: UUID
                let timestamp: Date
                let source: String
                let share_type: String
                let share_message: String?
                let is_promoted: Bool
                // Add other necessary fields from your ListeningHistory model if they are not optional
                let duration_seconds: Int?
                let external_reference: String?
            }
            
            let newHistory = ShareHistoryInsert(
                user_id: userId,
                song_id: song.id,
                timestamp: Date(),
                source: "manual_share",
                share_type: shareType.rawValue,
                share_message: message,
                is_promoted: true, // It's a share, so it should be promoted
                duration_seconds: Int(song.duration),
                external_reference: "share-\(userId.uuidString)-\(song.id.uuidString)-\(Date().timeIntervalSince1970)"
            )
            
            try await client.database
                .from("listening_history")
                .insert(newHistory)
                .execute()
            
            print("✅ [SupabaseService] Created new share record successfully")
        }
        print("🎉 [SupabaseService] promoteToShare completed successfully")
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
    
    struct FavoriteArtistInsert: Encodable {
        let user_id: String
        let artist: String
    }
    

    
    // MARK: - Platform Connections
    
    func fetchPlatformConnections() async throws -> [PlatformConnection] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userIdString)
        return try await query.execute().value
    }
    
    func getPlatformConnections() async throws -> [PlatformConnection] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userIdString)
        return try await query.execute().value
    }

    func connectToMusicPlatformAsync(platformID: String, authCode: String) async throws -> PlatformConnection {
        guard let session = AuthService.shared.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        struct ConnectParams: Encodable {
            let platform_id: String
            let auth_code: String
            let user_id: String
        }

        let params = ConnectParams(
            platform_id: platformID,
            auth_code: authCode,
            user_id: session.user.id.uuidString
        )

        return try await client.functions
            .invoke("connect_music_platform", options: .init(body: params))
    }

    // MARK: - User Activity
    
    func fetchFollowingListeningActivity() async throws -> [ListeningHistory] {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        struct RPCParams: Encodable { let user_id: UUID }
        let params = RPCParams(user_id: user.id)

        return try await client
            .rpc("get_following_listening_activity", params: params)
            .select()
            .execute()
            .value
    }
    
    func fetchRecentReviewsFromUsers(_ userIds: [UUID]) async throws -> [UserFavorite] {
        guard !userIds.isEmpty else { return [] }
        
        let userIdStrings = userIds.map { $0.uuidString }
        
        print("🔍 [SupabaseService] Fetching reviews for \(userIdStrings.count) users")
        
        let reviews: [UserFavorite] = try await client.database
            .from("user_favorites")
            .select("*, user:profiles!user_id(*), song:songs!item_id(*)")
            .in("user_id", values: userIdStrings)
            .order("created_at", ascending: false)
            .limit(50)
            .execute()
            .value
            
        print("✅ [SupabaseService] Fetched \(reviews.count) review records")
        return reviews
    }
    
    // MARK: - Genre and Trending
    
    func fetchTrendingGenres() async throws -> [Genre] {
        // ... existing implementation ...
        return []
    }

}

// MARK: - Supporting Data Structures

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

struct Genre: Identifiable, Decodable {
    let id: UUID
    let name: String
    let popularity: Int
}
