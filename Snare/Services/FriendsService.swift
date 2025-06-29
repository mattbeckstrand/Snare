import Foundation
import Supabase

@MainActor
class FriendsService {
    static let shared = FriendsService()
    let client = SupabaseService.shared.client

    // MARK: - Friend Operations

    func sendFriendRequest(to friendId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        let friendRequest = Friend(userId: currentUserId, friendId: friendId, status: .pending)
        
        try await client
            .from("friends")
            .insert(friendRequest)
            .execute()
    }
    
    func acceptFriendRequest(from friendId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        try await client
            .from("friends")
            .update(["status": "accepted"])
            .eq("user_id", value: friendId)
            .eq("friend_id", value: currentUserId)
            .execute()
    }
    
    func removeFriend(userId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        try await client
            .from("friends")
            .delete()
            .or("and(user_id.eq.\(currentUserId),friend_id.eq.\(userId)),and(user_id.eq.\(userId),friend_id.eq.\(currentUserId))")
            .execute()
    }

    func getFriendStatus(for userId: UUID) async throws -> FriendStatus {
        let currentUserId = try await client.auth.user().id
        
        let response: [Friend] = try await client
            .from("friends")
            .select()
            .or("and(user_id.eq.\(currentUserId),friend_id.eq.\(userId)),and(user_id.eq.\(userId),friend_id.eq.\(currentUserId))")
            .limit(1)
            .execute()
            .value

        guard let friendship = response.first else { return .none }
        
        if friendship.status == .accepted {
            return .friends
        }
        
        if friendship.userId == currentUserId {
            return .requested // Current user sent the request
        } else {
            return .incoming // Current user received the request
        }
    }
    
    func fetchFriends() async throws -> [Profile] {
        let currentUserId = try await client.auth.user().id
        
        let response: [Friend] = try await client
            .from("friends")
            .select()
            .or("user_id.eq.\(currentUserId),friend_id.eq.\(currentUserId)")
            .eq("status", value: "accepted")
            .execute()
            .value
            
        let friendIds = response.map { $0.userId == currentUserId ? $0.friendId : $0.userId }
        
        if friendIds.isEmpty { return [] }

        return try await client
            .from("profiles")
            .select()
            .in("id", value: friendIds)
            .execute()
            .value
    }
    
    func fetchIncomingRequests() async throws -> [Profile] {
        let currentUserId = try await client.auth.user().id
        
        let response: [Friend] = try await client
            .from("friends")
            .select("user_id")
            .eq("friend_id", value: currentUserId)
            .eq("status", value: "pending")
            .execute()
            .value

        let requesterIds = response.map { $0.userId }
        
        if requesterIds.isEmpty { return [] }

        return try await client
            .from("profiles")
            .select()
            .in("id", value: requesterIds)
            .execute()
            .value
    }

    func searchUsers(query: String) async throws -> [Profile] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        
        return try await client
            .from("profiles")
            .select()
            .ilike("username", value: "%\(query)%")
            .limit(10)
            .execute()
            .value
    }
}

// Add a simple struct to represent the 'friends' table
struct Friend: Codable {
    let userId: UUID
    let friendId: UUID
    var status: FriendStatus

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case friendId = "friend_id"
        case status
    }
}

enum FriendStatus: String, Codable {
    case pending
    case accepted
    case friends
    case requested
    case incoming
    case none
}