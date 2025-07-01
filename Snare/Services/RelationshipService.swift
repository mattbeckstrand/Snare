import Foundation
import Supabase

enum RelationshipStatus: String, Codable {
    case following
    case pending
    case notFollowing
    case isSelf
}

enum RelationshipActionError: Error {
    case alreadyExists
}

@MainActor
class RelationshipService {
    static let shared = RelationshipService()
    let client = SupabaseService.shared.client

    // MARK: - Follow/Unfollow Operations

    func follow(userId: UUID) async throws {
        let currentUserId = try await client.auth.user().id

        // Check if a relationship already exists
        let existingRelationship: [UserRelationship] = try await client.from("user_relationships")
            .select()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .limit(1)
            .execute()
            .value

        if !existingRelationship.isEmpty {
            throw RelationshipActionError.alreadyExists
        }
        
        // Assuming private profiles require requests.
        // For public profiles, this could be .accepted directly.
        let relationship = UserRelationship(followerId: currentUserId, followingId: userId, status: .pending)
        
        try await client
            .from("user_relationships")
            .insert(relationship)
            .execute()
    }
    
    func unfollow(userId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        _ = try await client
            .from("user_relationships")
            .delete()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .execute()
    }

    func acceptFollowRequest(from followerId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        _ = try await client
            .from("user_relationships")
            .update(["status": "following"])
            .eq("follower_id", value: followerId)
            .eq("following_id", value: currentUserId)
            .select()
            .execute()
            .value
    }
    
    func declineFollowRequest(from followerId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        try await client
            .from("user_relationships")
            .delete()
            .eq("follower_id", value: followerId)
            .eq("following_id", value: currentUserId)
            .execute()
    }

    // MARK: - Fetch Operations

    func fetchPendingFollowRequests() async throws -> [Profile] {
        let currentUserId = try await client.auth.user().id
        
        let pendingRequests: [UserRelationship] = try await client
            .from("user_relationships")
            .select("*")
            .eq("following_id", value: currentUserId)
            .eq("status", value: "pending")
            .execute()
            .value
            
        let ids = pendingRequests.map { $0.followerId }
        if ids.isEmpty { return [] }

        return try await client
            .from("profiles")
            .select()
            .in("id", values: ids)
            .execute()
            .value
    }

    func fetchFollowers(for userId: UUID) async throws -> [Profile] {
        let followerIds: [UserRelationship] = try await client
            .from("user_relationships")
            .select("*")
            .eq("following_id", value: userId)
            .eq("status", value: "following")
            .execute()
            .value
        
        let ids = followerIds.map { $0.followerId }
        if ids.isEmpty { return [] }

        return try await client
            .from("profiles")
            .select()
            .in("id", values: ids)
            .execute()
            .value
    }
    
    func fetchFollowing(for userId: UUID) async throws -> [Profile] {
        let followingIds: [UserRelationship] = try await client
            .from("user_relationships")
            .select("*")
            .eq("follower_id", value: userId)
            .eq("status", value: "following")
            .execute()
            .value
            
        let ids = followingIds.map { $0.followingId }
        if ids.isEmpty { return [] }

        return try await client
            .from("profiles")
            .select()
            .in("id", values: ids)
            .execute()
            .value
    }
    
    func getRelationshipStatus(for userId: UUID) async throws -> RelationshipStatus {
        let currentUserId = try await client.auth.user().id
        if currentUserId == userId { return .isSelf }

        // Check if the current user is following the target user
        let followingResponse: [UserRelationship] = try await client
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .limit(1)
            .execute()
            .value

        if let relationship = followingResponse.first {
            return relationship.status
        } else {
            return .notFollowing
        }
    }
    
    /// Get relationship status with explicit current user ID (for viewing other profiles)
    func getRelationshipStatus(for userId: UUID, currentUserId: UUID) async throws -> RelationshipStatus {
        if currentUserId == userId { return .isSelf }

        // Check if the current user is following the target user
        let followingResponse: [UserRelationship] = try await client
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .limit(1)
            .execute()
            .value

        if let relationship = followingResponse.first {
            return relationship.status
        } else {
            return .notFollowing
        }
    }

    func searchUsers(query: String) async throws -> [Profile] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        
        // Fetch profiles where username matches and discovery is enabled.
        // The ->> operator casts the JSONB value to text.
        return try await client
            .from("profiles")
            .select()
            .ilike("username", value: "%\(query)%")
            .eq("privacy_settings->>show_in_discovery", value: "true")
            .limit(10)
            .execute()
            .value
    }
}

struct UserRelationship: Codable {
    let followerId: UUID
    let followingId: UUID
    var status: RelationshipStatus

    enum CodingKeys: String, CodingKey {
        case followerId = "follower_id"
        case followingId = "following_id"
        case status
    }
}