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
        let session = try await client.auth.session
        let userIdString = session.user.id
        let updateStruct = UserProfileUpdate(bio: bio, avatar_url: avatarUrl, website_links: websiteLinks)
        let query = try client.database
            .from("profiles")
            .update(updateStruct)
            .eq("id", value: userIdString)
        try await query.execute()
    }
    
    struct FavoriteArtistInsert: Encodable {
        let user_id: String
        let artist: String
    }
    
    // Fetch the user's primary music platform
    func getPrimaryMusicPlatform() async throws -> MusicPlatform? {
        let user = try await ProfileService.shared.fetchCurrentUserProfileAsync()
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
        let userIdValue = try await client.auth.session.user.id
        guard let userId = UUID(uuidString: "\(userIdValue)") else {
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
    func fetchFriendsAsync() async throws -> [Profile] {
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
        return try JSONDecoder().decode([Profile].self, from: profilesData)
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
            review: review,
            rating: nil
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
            review: review,
            rating: nil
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
            review: review,
            rating: nil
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

// MARK: - Supporting Data Structures

struct UserFavoriteInsert: Encodable {
    let id: String
    let user_id: String
    let item_type: String
    let item_id: String
    let display_order: Int
    let created_at: String
    let item_metadata: String?
    let review: String?
    let rating: Int?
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

// MARK: - Extensions

extension SupabaseService {
    func fetchUserSongStatsByMonth(userId: String) async throws -> [SongMonthlyStat] {
        let response = try await client
            .rpc("get_user_song_stats_by_month", params: ["user_id": userId])
            .execute()
        let data = try JSONSerialization.data(withJSONObject: response.value as Any)
        return try JSONDecoder().decode([SongMonthlyStat].self, from: data)
    }
}

extension Date {
var iso8601String: String {
    ISO8601DateFormatter().string(from: self)
}
}
