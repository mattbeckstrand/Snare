import Foundation
import Combine
import SwiftUI
import Supabase
import Realtime
import GoTrue
import Storage

// Remove all @_exported imports since we're using models from Models.swift directly
@MainActor
class SupabaseService {
    static let shared = SupabaseService()
    
    // Use environment configuration instead of hardcoded values
    private let supabaseUrl = AppConfig.shared.supabaseUrl
    private let supabaseKey = AppConfig.shared.supabaseAnonKey
    private let spotifyClientId = AppConfig.shared.spotifyClientId
    private let appleTeamId = AppConfig.shared.appleTeamId
    
    var session: Any?
    
    private let client: SupabaseClient
    
    public var useMockData: Bool = false
    
    private init() {
        let supabaseUrlString = AppConfig.shared.supabaseUrl
        let supabaseAnonKey = AppConfig.shared.supabaseAnonKey
        guard let supabaseUrl = URL(string: supabaseUrlString) else {
            fatalError("Supabase configuration is missing or invalid.")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: supabaseAnonKey)
    }
     
    // MARK: - Authentication
    
    func getCurrentSession() -> Any? {
        return session
    }
    
    func signIn(email: String, password: String) async throws -> AuthResponse {
        let session = try await client.auth.signIn(email: email, password: password)
        let userAuth = UserAuth(
            id: session.user.id.uuidString,
            email: session.user.email ?? "",
            username: session.user.userMetadata["username"] as? String,
            createdAt: session.user.createdAt
        )
        return AuthResponse(session: userAuth, error: nil)
    }
    
    func signUp(email: String, password: String) async throws -> AuthResponse {
        let session = try await client.auth.signUp(email: email, password: password)
        let userAuth = UserAuth(
            id: session.user.id.uuidString,
            email: session.user.email ?? "",
            username: session.user.userMetadata["username"] as? String,
            createdAt: session.user.createdAt
        )
        return AuthResponse(session: userAuth, error: nil)
    }

    func signOutAsync() async throws {
        try await client.auth.signOut()
        self.session = nil
    }
    
    func signOut() -> AnyPublisher<Void, Error> {
        return Future<Void, Error> { promise in
            Task {
                do {
                    try await self.signOutAsync()
                    promise(.success(()))
                } catch {
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }
    
    // MARK: - User Profile
    
    var currentUser: UserAuth? {
        // TODO: This needs a proper implementation based on the session object
        guard let session = session as? Session else { return nil }
        return UserAuth(
            id: session.user.id.uuidString,
            email: session.user.email,
            username: session.user.userMetadata["username"] as? String,
            createdAt: session.user.createdAt
        )
    }
    
    func fetchCurrentUserProfile() -> AnyPublisher<User, Error> {
        guard let userId = currentUser?.id else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        return fetchUserProfile(userID: userId)
    }
    
    func fetchUserProfile(userID: String) -> AnyPublisher<User, Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userID)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [User].self, decoder: JSONDecoder())
            .tryMap { users in
                guard let user = users.first else {
                    throw SupabaseServiceError.profileNotFound
                }
                return user
            }
            .eraseToAnyPublisher()
    }
    
    func fetchCurrentUserProfileAsync() async throws -> Profile {
        let userId = try await getCurrentUserId()
        let profile: Profile = try await client.from("profiles")
            .select()
            .eq("id", value: userId.uuidString)
            .single()
            .execute()
            .value
        return profile
    }

    func fetchProfile(userId: String) async throws -> Profile {
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .execute()
            .value
        
        guard let profile = response.first else {
            throw SupabaseServiceError.profileNotFound
        }
        
        return profile
    }

    func updateProfile(_ profile: Profile) async throws {
        try await client.from("profiles")
            .update(profile)
            .eq("id", value: profile.id)
            .execute()
    }
    
    func uploadProfileImage(_ image: UIImage) async throws -> String? {
        guard let data = image.jpegData(compressionQuality: 0.5) else {
            return nil
        }
        let userId = try await getCurrentUserId()
        let filePath = "\(userId.uuidString)/profile.jpg"
        
        _ = try await client.storage.from("avatars")
            .upload(filePath, data: data, options: FileOptions(cacheControl: "3600", upsert: true))
            
        let response = try await client.storage.from("avatars").getPublicURL(path: filePath)
        return response.absoluteString
    }

    func createProfile(_ profile: Profile) async throws {
        try await client.from("profiles")
            .insert(profile)
            .execute()
    }

    func isUsernameTaken(_ username: String) async throws -> Bool {
        let profiles: [Profile] = try await client.from("profiles")
            .select()
            .eq("username", value: username)
            .execute()
            .value
        return !profiles.isEmpty
    }

    // MARK: - Listening History
    
    func trackListening(entry: ListeningHistory) -> AnyPublisher<Void, Error> {
        return Future<Void, Error> { promise in
            Task {
                do {
                    try await trackListeningAsync(entry: entry)
                    promise(.success(()))
                } catch {
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }
    
    func trackListeningAsync(entry: ListeningHistory) async throws {
        try await client
            .from("listening_history")
            .insert(entry)
            .execute()
    }
    
    func fetchUserListeningHistory(userID: String) -> AnyPublisher<[ListeningHistory], Error> {
         return Future<[ListeningHistory], Error> { promise in
            Task {
                do {
                    let history = try await fetchUserListeningHistoryAsync(userID: userID)
                    promise(.success(history))
                } catch {
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }
    
    func fetchUserListeningHistoryAsync(userID: String) async throws -> [ListeningHistory] {
        return try await client
            .from("listening_history")
            .select("*, song(*), platform(*)")
            .eq("user_id", value: userID)
            .order("timestamp", ascending: false)
            .execute()
            .value
    }
    
    func listeningHistoryExists(userId: String, songId: UUID, timestamp: Date) async throws -> Bool {
        let isoFormatter = ISO8601DateFormatter()
        let timestampString = isoFormatter.string(from: timestamp)
        let response: [ListeningHistory] = try await client
            .from("listening_history")
            .select()
            .eq("user_id", value: userId)
            .eq("song_id", value: songId.uuidString)
            .eq("timestamp", value: timestampString)
            .execute()
            .value
        return !response.isEmpty
    }
    
    func listeningHistoryExternalReferenceExists(externalReference: String) async throws -> Bool {
        let response: [ListeningHistory] = try await client
            .from("listening_history")
            .select()
            .eq("external_reference", value: externalReference)
            .execute()
            .value
        return !response.isEmpty
    }
    
    func getRecentPlaysForSong(songId: String, userId: String, withinSeconds: Int) async throws -> [ListeningHistory] {
        let now = Date()
        let cutoffTime = now.addingTimeInterval(-Double(withinSeconds))
        
        return try await client
            .from("listening_history")
            .select()
            .eq("song_id", value: songId)
            .eq("user_id", value: userId)
            .gte("timestamp", value: cutoffTime.iso8601)
            .execute()
            .value
    }

    // MARK: - Friends and Social
    
    func fetchFriends() -> AnyPublisher<[User], Error> {
        return Future<[User], Error> { promise in
            Task {
                do {
                    let friends = try await fetchFriendsAsync()
                    promise(.success(friends))
                } catch {
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }

    func fetchFriendsAsync() async throws -> [User] {
        let currentUserId = try await getCurrentUserId()
        let friendRelations: [Friend] = try await client.from("friends")
            .select("friend_id, user_id")
            .or("user_id.eq.\(currentUserId.uuidString),friend_id.eq.\(currentUserId.uuidString)")
            .eq("status", value: "accepted")
            .execute()
            .value

        let friendIds = friendRelations.map {
            $0.userId == currentUserId ? $0.friendId : $0.userId
        }

        if friendIds.isEmpty { return [] }

        return try await client.from("profiles")
            .select()
            .in("id", values: friendIds)
            .execute()
            .value
    }
    
    func fetchFriendsListeningActivity() -> AnyPublisher<[ListeningHistory], Error> {
        return Future<[ListeningHistory], Error> { promise in
            Task {
                do {
                    let activity = try await fetchFriendsListeningActivityAsync()
                    promise(.success(activity))
                } catch {
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }
    
    func fetchFriendsListeningActivityAsync() async throws -> [ListeningHistory] {
        let userId = try await getCurrentUserId()
        return try await client.rpc("get_friends_listening", params: ["user_id": userId.uuidString])
            .execute()
            .value
    }

    func searchUsers(query: String) async throws -> [User] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return try await client.from("profiles")
            .select()
            .or("username.ilike.%\(query)%,display_name.ilike.%\(query)%")
            .execute()
            .value
    }
    
    func searchUserByUsername(username: String) async throws -> Profile? {
        return try await client.from("profiles")
            .select()
            .eq("username", value: username)
            .single()
            .execute()
            .value
    }

    func sendFriendRequest(to userId: UUID) async throws {
        let currentUserId = try await getCurrentUserId()
        let friendRequest = Friend(userId: currentUserId, friendId: userId, status: "pending")
        try await client.from("friends")
            .insert(friendRequest)
            .execute()
    }
    
    func getFriendStatus(for userId: UUID) async throws -> String {
        let currentUserId = try await getCurrentUserId()
        let response: [Friend] = try await client.from("friends")
            .select()
            .or("and(user_id.eq.\(currentUserId.uuidString),friend_id.eq.\(userId.uuidString)),and(user_id.eq.\(userId.uuidString),friend_id.eq.\(currentUserId.uuidString))")
            .execute()
            .value

        if let row = response.first {
            if row.status == "accepted" { return "friends" }
            if row.status == "pending" {
                return row.userId == currentUserId ? "requested" : "none"
            }
        }
        return "none"
    }

    // MARK: - Favorites
    
    func addFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        let favorite = UserFavorite(
            id: UUID(),
            userId: userId,
            itemType: itemType,
            itemId: itemId.uuidString,
            displayOrder: nil,
            createdAt: Date(),
            rating: nil,
            review: nil,
            itemMetadata: nil
        )
        try await client.from("user_favorites")
            .insert(favorite)
            .execute()
    }

    func removeFavorite(userId: UUID, itemType: String, itemId: UUID) async throws {
        try await client.from("user_favorites")
            .delete()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: itemType)
            .eq("item_id", value: itemId.uuidString)
            .execute()
    }
    
    func fetchFavorites(userId: UUID, itemType: String) async throws -> [UserFavorite] {
        return try await client.from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: itemType)
            .order("display_order", ascending: true)
            .execute()
            .value
    }

    func favoriteExists(userId: UUID, itemId: UUID) async throws -> Bool {
        let response: [UserFavorite] = try await client.from("user_favorites")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_id", value: itemId.uuidString)
            .execute()
            .value
        return !response.isEmpty
    }

    func updateUserFavorite(id: UUID, rating: Int?, review: String?) async throws {
        struct FavoriteUpdate: Encodable {
            let rating: Int?
            let review: String?
        }
        
        let updateData = FavoriteUpdate(rating: rating, review: review)
        
        try await client.from("user_favorites")
            .update(updateData)
            .eq("id", value: id.uuidString)
            .execute()
    }
    
    func getFavoriteSongs() async throws -> [UserFavorite] {
        let userId = try await getCurrentUserId()
        return try await fetchFavorites(userId: userId, itemType: "song")
    }
    
    func getFavoriteAlbums() async throws -> [UserFavorite] {
        let userId = try await getCurrentUserId()
        return try await fetchFavorites(userId: userId, itemType: "album")
    }
    
    func getFavoriteArtists(for userId: UUID) async throws -> [UserFavorite] {
        return try await fetchFavorites(userId: userId, itemType: "artist")
    }

    // MARK: - Song, Album, Artist Operations (Upserts & Fetches)
    
    func upsertSong(_ song: Song) async throws -> Song {
        return try await client.from("songs")
            .upsert(song)
            .select()
            .single()
            .execute()
            .value
    }

    func upsertAlbum(_ album: Album) async throws -> Album {
        return try await client.from("albums")
            .upsert(album)
            .select()
            .single()
            .execute()
            .value
    }
    
    func upsertArtist(_ artist: Artist) async throws -> Artist {
        return try await client.from("artists")
            .upsert(artist, onConflict: "id")
            .select()
            .single()
            .execute()
            .value
    }

    func fetchSong(id: UUID) async throws -> Song {
        return try await client
            .from("songs")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    // MARK: - Music Platform Connections
    
    func getPlatformConnections() async throws -> [PlatformConnection] {
        let userId = try await getCurrentUserId()
        return try await client.from("platform_connections")
            .select()
            .eq("user_id", value: userId.uuidString)
            .execute()
            .value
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
    
    func savePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .insert(connection)
            .execute()
    }

    func updatePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .update(connection)
            .eq("id", value: connection.id)
            .execute()
    }
    
    // MARK: - Stats
    
    func getTopSongs(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [SongWithPlays] {
        struct Params: Encodable { let p_user_id: String; let p_limit: Int; let p_since: String? }
        let params = Params(p_user_id: userId, p_limit: limit, p_since: since?.iso8601)
        return try await client.rpc("get_top_songs", params: params)
            .execute()
            .value
    }

    func getTopAlbums(userId: String, since: Date? = nil, limit: Int = 10) async throws -> [AlbumWithPlays] {
        struct Params: Encodable { let p_user_id: String; let p_limit: Int; let p_since: String? }
        let params = Params(p_user_id: userId, p_limit: limit, p_since: since?.iso8601)
        return try await client.rpc("get_top_albums", params: params)
            .execute()
            .value
    }

    func getTopArtists(userId: String, since: Date?, limit: Int) async throws -> [ArtistWithPlays] {
        struct Params: Encodable { let user_id: String; let since_time: String?; let limit_count: Int }
        let params = Params(user_id: userId, since_time: since?.iso8601, limit_count: limit)
        return try await client.rpc("get_top_artists", params: params)
            .execute()
            .value
    }
    
    // MARK: - Profile Comments

    func fetchProfileComments(profileId: UUID) async throws -> [ProfileComment] {
        return try await client
            .from("profile_comments")
            .select("*, author:profiles!author_id(*)")
            .eq("profile_id", value: profileId.uuidString)
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    func addProfileComment(profileId: UUID, content: String) async throws {
        let authorId = try await getCurrentUserId()
        let comment = ProfileCommentInsert(
            profile_id: profileId.uuidString,
            author_id: authorId.uuidString,
            content: content
        )
        try await client
            .from("profile_comments")
            .insert(comment)
            .execute()
    }

    func deleteProfileComment(commentId: UUID) async throws {
        let currentUserId = try await getCurrentUserId()
        try await client
            .from("profile_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: currentUserId.uuidString) // Ensure only author can delete
            .execute()
    }
    
    // MARK: - Helper Functions & Structs

    // Helper to get the current authenticated user's UUID
    func getCurrentUserId() async throws -> UUID {
        let user = try await client.auth.user()
        return user.id
    }

    enum SupabaseServiceError: Error {
        case profileNotFound
        case notAuthenticated
    }

    struct ProfileComment: Identifiable, Codable, Hashable {
        let id: UUID
        let profileId: UUID
        let authorId: UUID
        let content: String
        let createdAt: Date
        let author: Profile?

        enum CodingKeys: String, CodingKey {
            case id
            case profileId = "profile_id"
            case authorId = "author_id"
            case content
            case createdAt = "created_at"
            case author
        }
    }

    struct ProfileCommentInsert: Encodable {
        let profile_id: String
        let author_id: String
        let content: String
    }
}

// Helper Extensions
extension Date {
    var iso8601: String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: self)
    }
}
