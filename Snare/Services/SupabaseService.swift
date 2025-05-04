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
    
    private var session: Session?
    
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
     
    // MARK: - Authentication
    
    func getCurrentSession() -> Session? {
        return session
    }
    
    func signIn(email: String, password: String) -> AnyPublisher<Session, Error> {
        // Mock implementation - would use actual Supabase SDK in production
        let url = URL(string: "\(supabaseUrl)/auth/v1/token?grant_type=password")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = [
            "email": email,
            "password": password
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: Session.self, decoder: JSONDecoder())
            .handleEvents(receiveOutput: { [weak self] session in
                self?.session = session
            })
            .eraseToAnyPublisher()
    }
    
    func signUp(email: String, password: String, username: String) -> AnyPublisher<Session, Error> {
        // Mock implementation - would use actual Supabase SDK in production
        let url = URL(string: "\(supabaseUrl)/auth/v1/signup")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = [
            "email": email,
            "password": password,
            "data": ["username": username]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: Session.self, decoder: JSONDecoder())
            .handleEvents(receiveOutput: { [weak self] session in
                self?.session = session
            })
            .eraseToAnyPublisher()
    }
    
    func signOut() -> AnyPublisher<Void, Error> {
        // Mock implementation - would use actual Supabase SDK in production
        let url = URL(string: "\(supabaseUrl)/auth/v1/logout")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map { _ in () }
            .handleEvents(receiveOutput: { [weak self] _ in
                self?.session = nil
            })
            .mapError { $0 as Error }
            .eraseToAnyPublisher()
    }
    
    // MARK: - User Profile
    
    var currentUser: UserAuth? {
        guard let user = session?.user else { return nil }
        return UserAuth(
            id: user.id.uuidString, // If user.id is UUID
            email: user.email ?? "",
            username: "",           // No username available here
            createdAt: Date()
        )
    }
    
    func fetchCurrentUserProfile() -> AnyPublisher<User, Error> {
        guard let session = session else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        let userId = session.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userId)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [User].self, decoder: JSONDecoder())
            .compactMap { $0.first }
            .eraseToAnyPublisher()
    }
    
    // MARK: - Music Listening
    
    func trackListening(entry: ListeningHistory) -> AnyPublisher<Void, Error> {
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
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
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchFriendsListeningActivity() -> AnyPublisher<[ListeningHistory], Error> {
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would use a JOIN query in actual Supabase
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = ["user_id": session!.user.id]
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
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([Song].self, from: data)
    }
    
    // MARK: - Communities
    
    func fetchCommunities() -> AnyPublisher<[Community], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/communities?select=*")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [Community].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchCommunityMessages(communityID: String) -> AnyPublisher<[CommunityMessage], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/community_messages?community_id=eq.\(communityID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [CommunityMessage].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func sendMessage(communityID: String, content: String) -> AnyPublisher<Void, Error> {
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/community_messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = [
            "user_id": session!.user.id,
            "community_id": communityID,
            "content": content,
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map { _ in () }
            .mapError { $0 as Error }
            .eraseToAnyPublisher()
    }
    
    func sendMessageAsync(communityID: String, content: String) async throws {
        guard session?.user.id != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/community_messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = [
            "user_id": session!.user.id,
            "community_id": communityID,
            "content": content,
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    // MARK: - Direct Messaging
    
    func fetchUserProfile(userID: String) -> AnyPublisher<User, Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userID)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [User].self, decoder: JSONDecoder())
            .compactMap { $0.first }
            .eraseToAnyPublisher()
    }
    
    func fetchConversations() -> AnyPublisher<[Conversation], Error> {
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/conversations?participant_ids=cs.{\(session!.user.id)}&order=updated_at.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [Conversation].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchDirectMessages(conversationID: String) -> AnyPublisher<[DirectMessage], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/direct_messages?conversation_id=eq.\(conversationID)&order=timestamp.asc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [DirectMessage].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func sendDirectMessage(conversationID: String, content: String) -> AnyPublisher<Void, Error> {
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/direct_messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = [
            "conversation_id": conversationID,
            "sender_id": session!.user.id,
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
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // First check if conversation exists
        let checkUrl = URL(string: "\(supabaseUrl)/rest/v1/conversations?participant_ids=cs.{\(self.session!.user.id),\(otherUserID)}")!
        var checkRequest = URLRequest(url: checkUrl)
        checkRequest.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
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
                    
                    let now = ISO8601DateFormatter().string(from: Date())
                    let body: [String: Any] = [
                        "participant_ids": [self.session!.user.id, otherUserID],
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
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [MusicPlatform].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func connectToMusicPlatform(platformID: String, authCode: String) -> AnyPublisher<PlatformConnection, Error> {
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would typically call an edge function that handles the OAuth flow
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/connect_music_platform")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = [
            "user_id": session!.user.id,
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
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        let userIdString = session!.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?select=*,platform(*)&user_id=eq.\(userIdString)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [PlatformConnection].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func updatePrimaryMusicPlatform(platformID: String) -> AnyPublisher<User, Error> {
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(session!.user.id)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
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
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would call a server function that handles syncing with music platform APIs
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/sync_music_platform_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = ["user_id": session!.user.id]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    // MARK: - Async Methods
    
    func trackListeningAsync(entry: ListeningHistory) async throws {
        guard session?.user.id != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(entry)
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func fetchFriendsListeningActivityAsync() async throws -> [ListeningHistory] {
        guard session?.user.id != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        // This would use a JOIN query in actual Supabase
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let body: [String: Any] = ["user_id": session!.user.id]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistory].self, from: data)
    }
    
    func signOutAsync() async throws {
        let url = URL(string: "\(supabaseUrl)/auth/v1/logout")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (_, _) = try await URLSession.shared.data(for: request)
        self.session = nil
    }
    
    func fetchCurrentUserProfileAsync() async throws -> User {
        guard session?.user.id != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(session!.user.id)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let users = try JSONDecoder().decode([User].self, from: data)
        guard let user = users.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        return user
    }
    
    func fetchUserListeningHistoryAsync(userID: String) async throws -> [ListeningHistory] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistory].self, from: data)
    }
    
    // MARK: - Song Management
    
    func storeSong(_ song: Song) async throws {
        // TODO: Implement actual Supabase song storage
        // This would involve making a POST request to your Supabase songs table
    }
    
    func getRecentSongs(limit: Int = 50) async throws -> [Song] {
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // ordered by timestamp DESC with a limit
        return []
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
    
    // MARK: - Community Messages
    
    func fetchMessages(communityID: String) -> AnyPublisher<[CommunityMessage], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/community_messages?community_id=eq.\(communityID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [CommunityMessage].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchMessagesAsync(communityID: String) async throws -> [CommunityMessage] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/community_messages?community_id=eq.\(communityID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([CommunityMessage].self, from: data)
    }
    
    func fetchUserProfileAsync(userID: String) async throws -> User {
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userID)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let users = try JSONDecoder().decode([User].self, from: data)
        guard let user = users.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        return user
    }
    
    func fetchCommunitiesAsync() async throws -> [Community] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/communities?select=*")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([Community].self, from: data)
    }
    
    // MARK: - Platform Connections
    
    func fetchPlatformConnectionsAsync() async throws -> [PlatformConnection] {
        guard session?.user.id != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        let userIdString = session!.user.id
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?user_id=eq.\(userIdString)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([PlatformConnection].self, from: data)
    }
    
    func getFavoriteAlbums() async throws -> [Album] {
        let userId = try await client.auth.session.user.id
        let query = client.database
            .from("favorite_albums")
            .select("*")
            .eq("user_id", value: userId.uuidString)
        return try await query.execute().value
    }
    
    func addFavoriteAlbum(_ album: Album) async throws {
        guard let userIdString = session?.user.id else { return }
        let favorite = UserFavorite(
            id: UUID(),
            userId: userIdString, // <-- Use the String directly
            itemType: "album",
            itemId: album.id,
            displayOrder: 0,
            createdAt: Date()
        )
        try await client.database
            .from("user_favorites")
            .insert(favorite)
            .execute()
    }
    
    func removeFavoriteAlbum(_ album: Album) async throws {
        guard let userIdString = session?.user.id else { return }
        try await client.database
            .from("user_favorites")
            .delete()
            .eq("user_id", value: userIdString) // Use the String directly
            .eq("item_type", value: "album")
            .eq("item_id", value: album.id.uuidString)
            .execute()
    }
    
    func addFavoriteSong(_ song: Song) async throws {
        guard let userIdString = session?.user.id else { return }
        let favorite = UserFavorite(
            id: UUID(),
            userId: userIdString, // <-- Use the String directly
            itemType: "song",
            itemId: song.id,
            displayOrder: 0,
            createdAt: Date()
        )
        try await client.database
            .from("user_favorites")
            .insert(favorite)
            .execute()
    }
    
    func removeFavoriteSong(_ song: Song) async throws {
        guard let userIdString = session?.user.id else { return }
        try await client.database
            .from("user_favorites")
            .delete()
            .eq("user_id", value: userIdString) // Use the String directly
            .eq("item_type", value: "song")
            .eq("item_id", value: song.id.uuidString)
            .execute()
    }
    
    func getPlatformConnections() async throws -> [PlatformConnection] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("platform_connections")
            .select("*, platform(*)")
            .eq("user_id", value: userIdString)
        return try await query.execute().value
    }
    
    func uploadProfileImage(_ image: UIImage) async throws -> String {
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            throw NSError(domain: "SupabaseService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Failed to convert image to data"])
        }
        
        let fileName = "\(UUID().uuidString).jpg"
        let path = "profile_images/\(fileName)"
        
        try await client.storage
            .from("avatars")
            .upload(
                path: path,
                file: imageData,
                options: FileOptions(contentType: "image/jpeg")
            )
        
        let url = try client.storage
            .from("avatars")
            .getPublicURL(path: path)
        
        return url.absoluteString
    }
    
    func updateUserProfile(name: String, bio: String, avatarUrl: String?) async throws {
        let userIdString = try await client.auth.session.user.id
        let query = try client.database
            .from("profiles")
            .update([
                "display_name": name,
                "bio": bio,
                "avatar_url": avatarUrl
            ])
            .eq("id", value: userIdString)
        try await query.execute()
    }
    
    // MARK: - Profile Operations
    
    func fetchProfile(userId: UUID) async throws -> Profile {
        return try await client.database
            .from("profiles")
            .select()
            .eq("id", value: userId.uuidString)
            .single()
            .execute()
            .value
    }
    
    func updateProfile(_ profile: Profile) async throws {
        try await client.database
            .from("profiles")
            .update(profile)
            .eq("id", value: profile.id.uuidString)
            .execute()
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
            .select("*, platform(*)")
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
            id: UUID(),
            userId: userId,
            itemType: itemType,
            itemId: itemId,
            displayOrder: 0,
            createdAt: Date()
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
    
    func saveListeningHistory(_ history: ListeningHistory) async throws {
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
    
    func saveSong(_ song: Song) async throws {
        try await client.database
            .from("songs")
            .insert(song)
            .execute()
    }
    
    func fetchSong(id: UUID) async throws -> Song {
        return try await client.database
            .from("songs")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }
    
    func getFavoriteSongs() async throws -> [Song] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("favorite_songs")
            .select("*")
            .eq("user_id", value: userIdString)
        return try await query.execute().value
    }
}

// Add this structure for Supabase database records
private struct FavoriteAlbumRecord: Codable {
    let id: String
    let userId: String
    let albumId: String
    let title: String
    let artist: String
    let artworkUrl: String
    let platformId: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case albumId = "album_id"
        case title
        case artist
        case artworkUrl = "artwork_url"
        case platformId = "platform_id"
    }
} 
