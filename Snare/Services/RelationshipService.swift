import Foundation
import Supabase

@MainActor
class RelationshipService {
    static let shared = RelationshipService()
    let client = SupabaseService.shared.client

    // MARK: - Follow/Unfollow Operations

    func follow(userId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        let relationship = UserRelationship(followerId: currentUserId, followingId: userId)
        
        try await client
            .from("user_relationships")
            .insert(relationship)
            .execute()
    }
    
    func unfollow(userId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        try await client
            .from("user_relationships")
            .delete()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .execute()
    }

    // MARK: - Fetch Operations

    func fetchFollowers(for userId: UUID) async throws -> [Profile] {
        let followerIds: [UserRelationship] = try await client
            .from("user_relationships")
            .select("follower_id")
            .eq("following_id", value: userId)
            .execute()
            .value
        
        let ids = followerIds.map { $0.followerId }
        if ids.isEmpty { return [] }

        return try await client
            .from("profiles")
            .select()
            .in("id", value: ids)
            .execute()
            .value
    }
    
    func fetchFollowing(for userId: UUID) async throws -> [Profile] {
        let followingIds: [UserRelationship] = try await client
            .from("user_relationships")
            .select("following_id")
            .eq("follower_id", value: userId)
            .execute()
            .value
            
        let ids = followingIds.map { $0.followingId }
        if ids.isEmpty { return [] }

        return try await client
            .from("profiles")
            .select()
            .in("id", value: ids)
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

        if !followingResponse.isEmpty {
            return .following
        } else {
            return .notFollowing
        }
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

struct UserRelationship: Codable {
    let followerId: UUID
    let followingId: UUID

    enum CodingKeys: String, CodingKey {
        case followerId = "follower_id"
        case followingId = "following_id"
    }
}

enum RelationshipStatus {
    case following
    case notFollowing
    case isSelf
}