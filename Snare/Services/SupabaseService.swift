import Foundation
import Combine
import SwiftUI

// Remove all @_exported imports since we're using models from Models.swift directly
@MainActor
class SupabaseService {
    static let shared = SupabaseService()
    
    // Set this to true to use mock data instead of actual API calls
    private let _useMockData = true
    
    // Public getter for useMockData
    var useMockData: Bool {
        return _useMockData
    }
    
    // Use environment configuration instead of hardcoded values
    private let supabaseUrl = AppConfig.shared.supabaseUrl
    private let supabaseKey = AppConfig.shared.supabaseAnonKey
    private let spotifyClientId = AppConfig.shared.spotifyClientId
    private let appleTeamId = AppConfig.shared.appleTeamId
    
    private var session: Session?
    
    private init() {
        if _useMockData {
            // Create a mock session for testing
            createMockSession()
        }
    }
    
    private func createMockSession() {
        let mockUser = UserAuth(id: "mock-user-id", email: "user@example.com")
        session = Session(accessToken: "mock-token", refreshToken: "mock-refresh", user: mockUser)
    }
    
    // MARK: - Authentication
    
    func getCurrentSession() -> Session? {
        return session
    }
    
    func signIn(email: String, password: String) -> AnyPublisher<Session, Error> {
        if _useMockData {
            // For demo purposes, accept any credentials
            let mockUser = UserAuth(id: "mock-user-id", email: email)
            let mockSession = Session(accessToken: "mock-token", refreshToken: "mock-refresh", user: mockUser)
            self.session = mockSession
            return Just(mockSession)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            // For demo purposes, automatically create and sign in a new user
            let mockUser = UserAuth(id: "mock-new-user-id", email: email)
            let mockSession = Session(accessToken: "mock-token", refreshToken: "mock-refresh", user: mockUser)
            self.session = mockSession
            return Just(mockSession)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            // For demo purposes, just clear the session
            self.session = nil
            return Just(())
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        return session?.user
    }
    
    func fetchCurrentUserProfile() -> AnyPublisher<User, Error> {
        if _useMockData {
            // Return mock user data
            let mockUser = User(
                id: "mock-user-id",
                username: "musiclover",
                displayName: "Music Lover",
                avatarUrl: nil,
                bio: "I love listening to all kinds of music!",
                primaryMusicPlatformID: nil,
                createdAt: Date().addingTimeInterval(-3600 * 24 * 30) // 30 days ago
            )
            return Just(mockUser)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(session!.user.id)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [User].self, decoder: JSONDecoder())
            .compactMap { $0.first }
            .eraseToAnyPublisher()
    }
    
    // MARK: - Music Listening
    
    func trackListening(entry: ListeningHistoryEntry) -> AnyPublisher<Void, Error> {
        if _useMockData {
            // Store in mock data and return success
            mockListeningHistory.append(entry)
            return Just(())
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
    
    func fetchUserListeningHistory(userID: String) -> AnyPublisher<[ListeningHistoryEntry], Error> {
        if _useMockData {
            // Create mock listening history
            let mockHistory = generateMockListeningHistory(count: 10)
            return Just(mockHistory)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistoryEntry].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchFriendsListeningActivity() -> AnyPublisher<[ListeningHistoryEntry], Error> {
        if _useMockData {
            // Create mock friend activity
            let mockActivity = generateMockFriendActivity(count: 5)
            return Just(mockActivity)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
            .decode(type: [ListeningHistoryEntry].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    // MARK: - Genre and Trending
    
    func fetchTrendingSongs(genre: String? = nil, limit: Int = 20) -> AnyPublisher<[Song], Error> {
        if _useMockData {
            var mockSongs = generateMockSongs(count: 20)
            
            // Filter by genre if needed
            if let genre = genre {
                mockSongs = mockSongs.filter { $0.genre == genre }
            }
            
            // Sort by "popularity" (random for mock data)
            mockSongs.shuffle()
            
            // Limit to requested count
            let limitedSongs = Array(mockSongs.prefix(limit))
            
            return Just(limitedSongs)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            var mockSongs = generateMockSongs(count: 20)
            
            // Filter by genre if needed
            if let genre = genre {
                mockSongs = mockSongs.filter { $0.genre == genre }
            }
            
            // Sort by "popularity" (random for mock data)
            mockSongs.shuffle()
            
            // Limit to requested count
            return Array(mockSongs.prefix(limit))
        }
        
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
        if _useMockData {
            let mockCommunities = generateMockCommunities(count: 15)
            return Just(mockCommunities)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/communities?select=*")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [Community].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchCommunityMessages(communityID: String) -> AnyPublisher<[CommunityMessage], Error> {
        if _useMockData {
            // Create mock messages
            let mockMessages = generateMockMessages(communityID: communityID, count: 20)
            return Just(mockMessages)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            // Generate mock user
            let mockFriends = generateMockFriends(count: 10)
            if let mockUser = mockFriends.first(where: { $0.id == userID }) {
                return Just(mockUser)
                    .setFailureType(to: Error.self)
                    .eraseToAnyPublisher()
            }
            
            // If not found, create a new mock user
            let mockUser = User(
                id: userID,
                username: "user\(Int.random(in: 1000...9999))",
                displayName: "User \(Int.random(in: 100...999))",
                avatarUrl: "https://example.com/avatar/\(Int.random(in: 1...10)).jpg",
                bio: "This is a mock user profile for testing.",
                primaryMusicPlatformID: nil,
                createdAt: Date().addingTimeInterval(-3600 * 24 * TimeInterval(Int.random(in: 10...100)))
            )
            
            return Just(mockUser)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            // Generate mock conversations
            let mockConversations = generateMockConversations(count: 5)
            return Just(mockConversations)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            // Generate mock direct messages
            let mockMessages = generateMockDirectMessages(conversationID: conversationID, count: 20)
            return Just(mockMessages)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/direct_messages?conversation_id=eq.\(conversationID)&order=timestamp.asc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [DirectMessage].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func sendDirectMessage(conversationID: String, content: String) -> AnyPublisher<Void, Error> {
        if _useMockData {
            // For mock mode, just return success
            return Just(())
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            // Check if a conversation already exists
            let mockConversations = generateMockConversations(count: 5)
            guard session?.user.id != nil else {
                return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                    .eraseToAnyPublisher()
            }
            
            // Look for existing conversation
            if let existingConversation = mockConversations.first(where: { 
                $0.participantIDs.contains(self.session!.user.id) && $0.participantIDs.contains(otherUserID)
            }) {
                return Just(existingConversation)
                    .setFailureType(to: Error.self)
                    .eraseToAnyPublisher()
            }
            
            // Create a new conversation
            let newConversation = Conversation(
                id: "conv-\(UUID().uuidString.prefix(8))",
                participantIDs: [self.session!.user.id, otherUserID],
                lastMessageID: nil,
                updatedAt: Date(),
                createdAt: Date()
            )
            
            return Just(newConversation)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
    
    // Helper methods to generate mock data
    private func generateMockListeningHistory(count: Int) -> [ListeningHistoryEntry] {
        let mockSongs = generateMockSongs(count: count)
        let mockUser = User(
            id: "mock-user-id",
            username: "musiclover",
            displayName: "Music Lover",
            avatarUrl: nil,
            bio: "I love music!",
            primaryMusicPlatformID: nil,
            createdAt: Date()
        )
        
        return mockSongs.enumerated().map { index, song in
            ListeningHistoryEntry(
                id: "history-\(index)",
                userID: mockUser.id,
                songID: song.id,
                platformID: nil,
                timestamp: Date().addingTimeInterval(-Double(index * 3600)),
                durationSeconds: Int(song.duration),
                source: .manual,
                externalReference: nil,
                user: mockUser,
                song: song,
                platform: nil
            )
        }
    }
    
    private func generateMockSongs(count: Int) -> [Song] {
        return (0..<count).map { index in
            Song(
                id: "song-\(index)",
                title: "Mock Song \(index)",
                artist: "Mock Artist",
                album: "Mock Album",
                albumArtUrl: "https://example.com/album.jpg",
                duration: 180,
                genre: "Pop",
                releaseDate: Date(),
                appleMusicID: nil,
                spotifyID: nil
            )
        }
    }
    
    private func generateMockFriendActivity(count: Int) -> [ListeningHistoryEntry] {
        let mockFriends = (0..<count).map { index in
            User(
                id: "friend-\(index)",
                username: "friend\(index)",
                displayName: "Friend \(index)",
                avatarUrl: nil,
                bio: "Friend's bio",
                primaryMusicPlatformID: nil,
                createdAt: Date()
            )
        }
        
        let mockSongs = generateMockSongs(count: count)
        
        return zip(mockFriends, mockSongs).enumerated().map { index, pair in
            let (friend, song) = pair
            return ListeningHistoryEntry(
                id: "friend-history-\(index)",
                userID: friend.id,
                songID: song.id,
                platformID: nil,
                timestamp: Date().addingTimeInterval(-Double(index * 1800)),
                durationSeconds: Int(song.duration),
                source: .manual,
                externalReference: nil,
                user: friend,
                song: song,
                platform: nil
            )
        }
    }
    
    private func generateMockCommunities(count: Int) -> [Community] {
        let communityData: [(String, String, CommunityType)] = [
            ("Taylor Swift Fans", "For all Swifties to discuss Taylor's music and tours", .artist),
            ("Hip-Hop Heads", "Discussing all things hip-hop, from old school to modern", .genre),
            ("Rock Classics", "Celebrating the greatest rock albums of all time", .genre),
            ("Abbey Road Appreciation", "For fans of The Beatles' iconic album", .album),
            ("Electronic Music Lovers", "From EDM to ambient, discussing electronic music", .genre)
        ]
        
        return (0..<min(count, communityData.count)).map { index in
            let (name, description, type) = communityData[index]
            return Community(
                id: UUID().uuidString,
                name: name,
                description: description,
                imageUrl: nil,
                memberCount: Int.random(in: 100...1000),
                type: type,
                createdAt: Date().addingTimeInterval(-Double.random(in: 0...(86400 * 365)))
            )
        }
    }
    
    private func generateMockMessages(communityID: String, count: Int) -> [CommunityMessage] {
        var mockMessages: [CommunityMessage] = []
        
        let users = [
            User(
                id: "user1",
                username: "jazzfan42",
                displayName: "Jazz Enthusiast",
                avatarUrl: nil,
                bio: "I love jazz and classical music",
                primaryMusicPlatformID: nil,
                createdAt: Date().addingTimeInterval(-3600 * 24 * 90)
            ),
            User(
                id: "user2",
                username: "rockstar",
                displayName: "Rock Legend",
                avatarUrl: nil,
                bio: "Living for the music!",
                primaryMusicPlatformID: nil,
                createdAt: Date().addingTimeInterval(-3600 * 24 * 45)
            ),
            User(
                id: "user3",
                username: "edmlover",
                displayName: "Festival Goer",
                avatarUrl: nil,
                bio: "Dancing to the beat",
                primaryMusicPlatformID: nil,
                createdAt: Date().addingTimeInterval(-3600 * 24 * 30)
            )
        ]
        
        for i in 0..<count {
            let user = users[i % users.count]
            let message = CommunityMessage(
                id: "msg-\(i)",
                userID: user.id,
                communityID: communityID,
                content: "This is message \(i + 1) in the community. Sharing thoughts about music!",
                timestamp: Date().addingTimeInterval(Double(-i) * 3600), // One hour apart
                user: user
            )
            mockMessages.append(message)
        }
        
        return mockMessages
    }
    
    // Helper methods to generate mock data for direct messaging
    private func generateMockConversations(count: Int) -> [Conversation] {
        guard session?.user.id != nil else { return [] }
        
        let mockFriends = generateMockFriends(count: count)
        var mockConversations: [Conversation] = []
        
        for i in 0..<count {
            let friend = mockFriends[i]
            let createdAt = Date().addingTimeInterval(-3600.0 * 24.0 * Double(i))
            let updatedAt = Date().addingTimeInterval(-3600.0 * Double(i))
            
            let conversation = Conversation(
                id: "conv-\(i)",
                participantIDs: [session!.user.id, friend.id],
                lastMessageID: "msg-\(i)-\(Int.random(in: 5...15))",
                updatedAt: updatedAt,
                createdAt: createdAt
            )
            mockConversations.append(conversation)
        }
        
        return mockConversations
    }
    
    private func generateMockDirectMessages(conversationID: String, count: Int) -> [DirectMessage] {
        guard session?.user.id != nil else { return [] }
        
        // Extract conversation number to get consistent other user ID
        let convNumberString = conversationID.replacingOccurrences(of: "conv-", with: "")
        let convNumber = Int(convNumberString) ?? 0
        let mockFriends = generateMockFriends(count: convNumber + 1)
        let otherUserID = mockFriends[convNumber].id
        let otherUser = mockFriends[convNumber]
        
        var mockMessages: [DirectMessage] = []
        
        // Generate sample message contents
        let messageContents = [
            "Hey, how's it going?",
            "I'm listening to a great song right now!",
            "Have you heard the new album?",
            "What music are you into these days?",
            "That concert was amazing!",
            "Did you see that new music video?",
            "I'm creating a new playlist, any suggestions?",
            "This artist is so underrated!",
            "I can't stop listening to this song on repeat",
            "What do you think of this band's new direction?",
            "I just discovered this awesome indie artist",
            "The lyrics in this song are so meaningful",
            "This beat is fire 🔥",
            "Would you be interested in going to this concert?",
            "I think you'd really like this song",
            "This reminds me of that playlist you made",
            "What's your favorite album of all time?",
            "I miss going to live shows",
            "Have you been using Snare for long?",
            "I'm really enjoying discovering new music through this app"
        ]
        
        // Start from 24 hours ago, with messages getting progressively newer
        let startTime = Date().addingTimeInterval(-86400)
        
        for i in 0..<count {
            let timestamp = startTime.addingTimeInterval(Double(i) * 3600.0 / Double(count) * 24.0)
            let isFromCurrentUser = i % 2 == 0
            let senderID = isFromCurrentUser ? session!.user.id : otherUserID
            
            let message = DirectMessage(
                id: "msg-\(conversationID)-\(i)",
                conversationID: conversationID,
                senderID: senderID,
                content: messageContents[i % messageContents.count],
                timestamp: timestamp,
                isRead: true,
                sender: isFromCurrentUser ? nil : otherUser
            )
            mockMessages.append(message)
        }
        
        return mockMessages
    }
    
    // Add the missing generateMockFriends function
    private func generateMockFriends(count: Int) -> [User] {
        return (0..<count).map { index in
            User(
                id: "friend-\(index)",
                username: "friend\(index)",
                displayName: "Friend \(index)",
                avatarUrl: nil,
                bio: "Friend's bio",
                primaryMusicPlatformID: nil,
                createdAt: Date()
            )
        }
    }
    
    // MARK: - Music Platform Integration
    
    func fetchMusicPlatforms() -> AnyPublisher<[MusicPlatform], Error> {
        if _useMockData {
            // Return mock music platforms
            let platforms = [
                MusicPlatform.appleMusic,
                MusicPlatform.spotify
            ]
            return Just(platforms)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/music_platforms?select=*&is_active=eq.true")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [MusicPlatform].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func connectToMusicPlatform(platformID: String, authCode: String) -> AnyPublisher<PlatformConnection, Error> {
        if _useMockData {
            // Create mock platform connection
            let mockConnection = PlatformConnection(
                id: UUID().uuidString,
                userID: session?.user.id ?? "mock-user-id",
                platformID: platformID,
                platform: platformID.contains("apple") ? 
                    MusicPlatform(
                        id: "apple-music-id",
                        name: "Apple Music",
                        iconUrl: nil,
                        apiIdentifier: "apple_music",
                        isActive: true,
                        createdAt: Date()
                    ) : 
                    MusicPlatform(
                        id: "spotify-id",
                        name: "Spotify",
                        iconUrl: nil,
                        apiIdentifier: "spotify",
                        isActive: true,
                        createdAt: Date()
                    ),
                accessToken: "mock-access-token",
                refreshToken: "mock-refresh-token",
                tokenExpiresAt: Date().addingTimeInterval(3600), // 1 hour from now
                isActive: true,
                createdAt: Date(),
                updatedAt: Date()
            )
            return Just(mockConnection)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
        if _useMockData {
            // Return mock connections
            let mockConnections = [
                PlatformConnection(
                    id: UUID().uuidString,
                    userID: session?.user.id ?? "mock-user-id",
                    platformID: "spotify",
                    platform: MusicPlatform(
                        id: "spotify",
                        name: "Spotify",
                        iconUrl: nil,
                        apiIdentifier: "spotify",
                        isActive: true,
                        createdAt: Date()
                    ),
                    accessToken: "mock-spotify-token",
                    refreshToken: "mock-refresh-token",
                    tokenExpiresAt: Date().addingTimeInterval(3600),
                    isActive: true,
                    createdAt: Date().addingTimeInterval(-86400), // 1 day ago
                    updatedAt: Date()
                )
            ]
            return Just(mockConnections)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
        guard session?.user.id != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?select=*,platform(*)&user_id=eq.\(session!.user.id)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [PlatformConnection].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func updatePrimaryMusicPlatform(platformID: String) -> AnyPublisher<User, Error> {
        if _useMockData {
            // Update mock user
            let mockUser = User(
                id: session?.user.id ?? "mock-user-id",
                username: "musiclover",
                displayName: "Music Lover",
                avatarUrl: nil,
                bio: "I love listening to all kinds of music!",
                primaryMusicPlatformID: platformID,
                createdAt: Date().addingTimeInterval(-3600 * 24 * 30) // 30 days ago
            )
            return Just(mockUser)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
    
    func syncMusicPlatformHistory() -> AnyPublisher<[ListeningHistoryEntry], Error> {
        if _useMockData {
            // Generate mock history entries
            let mockEntries = generateMockListeningHistory(count: 20)
            return Just(mockEntries)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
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
            .decode(type: [ListeningHistoryEntry].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    // Mock data storage
    private var mockListeningHistory: [ListeningHistoryEntry] = []
    
    // MARK: - Async Methods
    
    func trackListeningAsync(entry: ListeningHistoryEntry) async throws {
        if _useMockData {
            // Store in mock data
            mockListeningHistory.append(entry)
            return
        }
        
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
    
    func fetchFriendsListeningActivityAsync() async throws -> [ListeningHistoryEntry] {
        if _useMockData {
            // Create mock friend activity
            return generateMockFriendActivity(count: 5)
        }
        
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
        return try JSONDecoder().decode([ListeningHistoryEntry].self, from: data)
    }
    
    func signOutAsync() async throws {
        if _useMockData {
            self.session = nil
            return
        }
        
        let url = URL(string: "\(supabaseUrl)/auth/v1/logout")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (_, _) = try await URLSession.shared.data(for: request)
        self.session = nil
    }
    
    func fetchCurrentUserProfileAsync() async throws -> User {
        if _useMockData {
            return User(
                id: "mock-user-id",
                username: "musiclover",
                displayName: "Music Lover",
                avatarUrl: nil,
                bio: "I love listening to all kinds of music!",
                primaryMusicPlatformID: nil,
                createdAt: Date().addingTimeInterval(-3600 * 24 * 30)
            )
        }
        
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
    
    func fetchUserListeningHistoryAsync(userID: String) async throws -> [ListeningHistoryEntry] {
        if _useMockData {
            return generateMockListeningHistory(count: 10)
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistoryEntry].self, from: data)
    }
    
    // MARK: - Song Management
    
    func storeSong(_ song: Song) async throws {
        if _useMockData {
            // Mock implementation
            print("Mock: Storing song \(song.title)")
            return
        }
        
        // TODO: Implement actual Supabase song storage
        // This would involve making a POST request to your Supabase songs table
    }
    
    func getRecentSongs(limit: Int = 50) async throws -> [Song] {
        if _useMockData {
            // Return mock data
            return [
                Song(id: "1", title: "Mock Song 1", artist: "Mock Artist", album: "Mock Album", albumArtUrl: "", duration: 180, genre: "Pop", releaseDate: Date(), appleMusicID: nil, spotifyID: nil),
                Song(id: "2", title: "Mock Song 2", artist: "Mock Artist", album: "Mock Album", albumArtUrl: "", duration: 200, genre: "Rock", releaseDate: Date(), appleMusicID: nil, spotifyID: nil)
            ]
        }
        
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // ordered by timestamp DESC with a limit
        return []
    }
    
    func getSongsInDateRange(startDate: Date, endDate: Date) async throws -> [Song] {
        if _useMockData {
            // Return mock data
            return [
                Song(id: "1", title: "Mock Song 1", artist: "Mock Artist", album: "Mock Album", albumArtUrl: "", duration: 180, genre: "Pop", releaseDate: Date(), appleMusicID: nil, spotifyID: nil)
            ]
        }
        
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // with a date range filter
        return []
    }
    
    func getSongsByArtist(_ artist: String) async throws -> [Song] {
        if _useMockData {
            // Return mock data
            return [
                Song(id: "1", title: "Mock Song 1", artist: artist, album: "Mock Album", albumArtUrl: "", duration: 180, genre: "Pop", releaseDate: Date(), appleMusicID: nil, spotifyID: nil)
            ]
        }
        
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // filtered by artist name
        return []
    }
    
    func getSongsByAlbum(_ album: String) async throws -> [Song] {
        if _useMockData {
            // Return mock data
            return [
                Song(id: "1", title: "Mock Song 1", artist: "Mock Artist", album: album, albumArtUrl: "", duration: 180, genre: "Pop", releaseDate: Date(), appleMusicID: nil, spotifyID: nil)
            ]
        }
        
        // TODO: Implement actual Supabase query
        // This would involve making a GET request to your Supabase songs table
        // filtered by album name
        return []
    }
    
    // MARK: - Community Messages
    
    func fetchMessages(communityID: String) -> AnyPublisher<[CommunityMessage], Error> {
        if _useMockData {
            // Create mock messages
            let mockMessages = generateMockMessages(communityID: communityID, count: 20)
            return Just(mockMessages)
                .setFailureType(to: Error.self)
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/community_messages?community_id=eq.\(communityID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [CommunityMessage].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchMessagesAsync(communityID: String) async throws -> [CommunityMessage] {
        if _useMockData {
            // Create mock messages
            return generateMockMessages(communityID: communityID, count: 20)
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/community_messages?community_id=eq.\(communityID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([CommunityMessage].self, from: data)
    }
    
    func fetchUserProfileAsync(userID: String) async throws -> User {
        if _useMockData {
            // Generate mock user
            let mockFriends = generateMockFriends(count: 10)
            if let mockUser = mockFriends.first(where: { $0.id == userID }) {
                return mockUser
            }
            
            // If not found, create a new mock user
            return User(
                id: userID,
                username: "user\(Int.random(in: 1000...9999))",
                displayName: "User \(Int.random(in: 100...999))",
                avatarUrl: "https://example.com/avatar/\(Int.random(in: 1...10)).jpg",
                bio: "This is a mock user profile for testing.",
                primaryMusicPlatformID: nil,
                createdAt: Date().addingTimeInterval(-3600 * 24 * TimeInterval(Int.random(in: 10...100)))
            )
        }
        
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
        if _useMockData {
            return generateMockCommunities(count: 15)
        }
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
        
        if _useMockData {
            return [
                PlatformConnection(
                    id: "mock-spotify",
                    userID: session!.user.id,
                    platformID: "spotify",
                    platform: MusicPlatform(
                        id: "spotify",
                        name: "Spotify",
                        iconUrl: nil,
                        apiIdentifier: "spotify",
                        isActive: true,
                        createdAt: Date()
                    ),
                    accessToken: "mock-token",
                    refreshToken: "mock-refresh",
                    tokenExpiresAt: Date().addingTimeInterval(3600),
                    isActive: true,
                    createdAt: Date(),
                    updatedAt: Date()
                ),
                PlatformConnection(
                    id: "mock-apple",
                    userID: session!.user.id,
                    platformID: "apple_music",
                    platform: MusicPlatform(
                        id: "apple_music",
                        name: "Apple Music",
                        iconUrl: nil,
                        apiIdentifier: "apple_music",
                        isActive: true,
                        createdAt: Date()
                    ),
                    accessToken: "mock-token",
                    refreshToken: nil,
                    tokenExpiresAt: Date().addingTimeInterval(3600),
                    isActive: true,
                    createdAt: Date(),
                    updatedAt: Date()
                )
            ]
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?user_id=eq.\(session!.user.id)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([PlatformConnection].self, from: data)
    }
} 