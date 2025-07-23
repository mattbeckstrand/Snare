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

    func follow(userId: UUID, isPrivate: Bool) async throws {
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
        
        // Check if the target user allows follow requests
        let targetProfile: [Profile] = try await client.from("profiles")
            .select()
            .eq("id", value: userId.uuidString)
            .limit(1)
            .execute()
            .value
        
        if let profile = targetProfile.first {
            let allowsFollowRequests = profile.privacy_settings?.allow_follow_requests ?? true
            if !allowsFollowRequests {
                throw RelationshipActionError.alreadyExists // Reuse this error for now
            }
        }
        
        let status: RelationshipStatus = isPrivate ? .pending : .following
        let relationship = UserRelationship(followerId: currentUserId, followingId: userId, status: status)
        
        try await client
            .from("user_relationships")
            .insert(relationship)
            .execute()

        // Send notification for follow requests (both private and public accounts)
        let followerProfile: [Profile] = try await client.from("profiles").select().eq("id", value: currentUserId).execute().value
        if let profile = followerProfile.first {
            let data = NotificationData(
                followerId: currentUserId,
                followerName: profile.displayName ?? profile.username ?? "Someone",
                followerAvatarUrl: profile.avatar_url
            )
            
            if isPrivate {
                // Send follow request notification
                try await NotificationService.shared.createNotification(
                    userId: userId,
                    type: .follow,
                    title: "New Follow Request",
                    message: "\(profile.displayName ?? profile.username ?? "Someone") requested to follow you.",
                    data: data
                )
            } else {
                // Send follow notification for public accounts
                try await NotificationService.shared.createNotification(
                    userId: userId,
                    type: .follow,
                    title: "New Follower",
                    message: "\(profile.displayName ?? profile.username ?? "Someone") started following you.",
                    data: data
                )
            }
            
            // Send push notification
            await sendFollowNotification(to: userId, from: profile)
            // Notify UI to refresh friend-related data
            NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
        }
    }
    
    func unfollow(userId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        _ = try await client
            .from("user_relationships")
            .delete()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .execute()

        // Notify UI to refresh friend-related data
        NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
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

        // Send notification for accepted follow request
        let followerProfile: [Profile] = try await client.from("profiles").select().eq("id", value: currentUserId).execute().value
        if let profile = followerProfile.first {
            let data = NotificationData(
                followerId: currentUserId,
                followerName: profile.displayName ?? profile.username ?? "Someone",
                followerAvatarUrl: profile.avatar_url
            )
            try await NotificationService.shared.createNotification(
                userId: followerId,
                type: .follow,
                title: "Follow Request Accepted",
                message: "\(profile.displayName ?? profile.username ?? "Someone") accepted your follow request.",
                data: data
            )
        }
    }
    
    func declineFollowRequest(from followerId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        // Delete the follow request
        try await client
            .from("user_relationships")
            .delete()
            .eq("follower_id", value: followerId)
            .eq("following_id", value: currentUserId)
            .execute()
        
        // Optionally, you could add a "rejected_followers" table to track who has been rejected
        // This would prevent them from sending follow requests again
        // For now, we'll just delete the relationship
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

// MARK: - Push Notification Helpers

extension RelationshipService {
    private func sendFollowNotification(to userId: UUID, from followerProfile: Profile) async {
        do {
            let followerName = followerProfile.displayName ?? followerProfile.username ?? "Someone"
            
            await SocialNotificationService.shared.sendFollowNotification(
                to: userId.uuidString,
                from: followerName,
                followerId: followerProfile.id
            )
        } catch {
            print("❌ [RelationshipService] Failed to send follow notification: \(error)")
        }
    }
}