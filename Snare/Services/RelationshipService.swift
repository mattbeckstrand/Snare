import Foundation
import Supabase

enum RelationshipStatus: String, Codable {
    case following
    case pending
    case notFollowing
    case isSelf
    case hasPendingRequest
}

enum RelationshipActionError: Error {
    case alreadyExists
}

@MainActor
class RelationshipService {
    static let shared = RelationshipService()
    let client = SupabaseService.shared.client
    
    // MARK: - Caching
    private var relationshipCache: [String: RelationshipStatus] = [:]
    private var cacheTimestamps: [String: Date] = [:]
    private let cacheValidityDuration: TimeInterval = 300 // 5 minutes
    
    private func cacheKey(currentUserId: UUID, targetUserId: UUID) -> String {
        return "\(currentUserId.uuidString)_\(targetUserId.uuidString)"
    }
    
    private func isCacheValid(for key: String) -> Bool {
        guard let timestamp = cacheTimestamps[key] else { return false }
        return Date().timeIntervalSince(timestamp) < cacheValidityDuration
    }
    
    private func getCachedStatus(for key: String) -> RelationshipStatus? {
        guard isCacheValid(for: key) else {
            relationshipCache.removeValue(forKey: key)
            cacheTimestamps.removeValue(forKey: key)
            return nil
        }
        return relationshipCache[key]
    }
    
    private func cacheStatus(_ status: RelationshipStatus, for key: String) {
        relationshipCache[key] = status
        cacheTimestamps[key] = Date()
    }
    
    private func invalidateCache(for key: String) {
        relationshipCache.removeValue(forKey: key)
        cacheTimestamps.removeValue(forKey: key)
    }
    
    private func invalidateAllCacheForUser(_ userId: UUID) {
        let keysToRemove = relationshipCache.keys.filter { key in
            key.contains(userId.uuidString)
        }
        for key in keysToRemove {
            relationshipCache.removeValue(forKey: key)
            cacheTimestamps.removeValue(forKey: key)
        }
    }

    // MARK: - Follow/Unfollow Operations

    func follow(userId: UUID, isPrivate: Bool) async throws {
        print("🔍 [RelationshipService] Starting follow user: \(userId)")
        print("🔍 [RelationshipService] Is private account: \(isPrivate)")
        
        let currentUserId = try await client.auth.user().id
        print("🔍 [RelationshipService] Current user ID: \(currentUserId)")

        // Check if a relationship already exists
        print("🔍 [RelationshipService] Checking for existing relationship...")
        let existingRelationship: [UserRelationship] = try await client.from("user_relationships")
            .select()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .limit(1)
            .execute()
            .value

        if !existingRelationship.isEmpty {
            print("❌ [RelationshipService] Relationship already exists")
            throw RelationshipActionError.alreadyExists
        }
        
        // Check if the target user allows follow requests
        print("🔍 [RelationshipService] Checking target user profile...")
        let targetProfile: [Profile] = try await client.from("profiles")
            .select()
            .eq("id", value: userId.uuidString)
            .limit(1)
            .execute()
            .value
        
        if let profile = targetProfile.first {
            let allowsFollowRequests = profile.privacy_settings?.allow_follow_requests ?? true
            print("🔍 [RelationshipService] Target user allows follow requests: \(allowsFollowRequests)")
            if !allowsFollowRequests {
                print("❌ [RelationshipService] Target user does not allow follow requests")
                throw RelationshipActionError.alreadyExists // Reuse this error for now
            }
        }
        
        // Determine relationship status based on target user's privacy setting
        let targetUserIsPrivate = targetProfile.first?.privacy_settings?.is_private_account ?? false
        let status: RelationshipStatus = targetUserIsPrivate ? .pending : .following
        print("🔍 [RelationshipService] Setting relationship status to: \(status) (target user is private: \(targetUserIsPrivate))")
        let relationship = UserRelationship(followerId: currentUserId, followingId: userId, status: status)
        
        print("🔍 [RelationshipService] Creating relationship with status: \(status)")
        print("🔍 [RelationshipService] Relationship data: \(relationship)")
        
        do {
            let result = try await client
                .from("user_relationships")
                .insert(relationship)
                .execute()
            print("✅ [RelationshipService] Follow relationship created successfully")
            print("🔍 [RelationshipService] Database result: \(result)")
        } catch {
            print("❌ [RelationshipService] Error creating follow relationship: \(error)")
            print("🔍 [RelationshipService] Error details: \(error.localizedDescription)")
            print("🔍 [RelationshipService] Error type: \(type(of: error))")
            throw error
        }

        // Update cache
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        cacheStatus(status, for: cacheKey)


        // Send notification based on target user's privacy setting
        let followerProfile: [Profile] = try await client.from("profiles").select().eq("id", value: currentUserId).execute().value
        if let profile = followerProfile.first {
            let followerName = profile.displayName ?? profile.username ?? "Someone"
            
            // Use the targetUserIsPrivate value we calculated earlier for notification type
            print("🔍 [RelationshipService] Target user privacy setting - is_private: \(targetUserIsPrivate)")
            print("🔍 [RelationshipService] Current user privacy setting (isPrivate parameter): \(isPrivate)")
            print("🔍 [RelationshipService] Target profile: \(targetProfile.first?.id ?? "nil")")
            
            if targetUserIsPrivate {
                // Send follow request notification for private accounts
                print("🔔 [RelationshipService] Sending follow request notification to private account")
                await SocialNotificationService.shared.sendFollowRequestNotification(
                    to: userId.uuidString,
                    from: followerName,
                    requesterId: currentUserId.uuidString
                )
            } else {
                // Send follow notification for public accounts
                print("🔔 [RelationshipService] Sending follow notification to public account")
                await SocialNotificationService.shared.sendFollowNotification(
                    to: userId.uuidString,
                    from: followerName,
                    followerId: currentUserId.uuidString
                )
            }
            
            // INSTAGRAM-GRADE FIX: Invalidate all related caches immediately
            await MainActor.run {
                SharedDataManager.shared.invalidateFollowingCache()
                SharedDataManager.shared.invalidatePopularCache() // Also clears suggested users
                HomeViewCacheManager.shared.invalidateAllCaches() // Clear feed cache when following changes
            }
            
            // Notify UI to refresh friend-related data
            NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
            
            print("🔧 [RELATIONSHIP FIX] Invalidated caches after following user: \(userId)")
            
            // Mark tutorial as completed when user follows someone (same as first review)
            UserDefaults.standard.set(true, forKey: "first_review_completed_\(currentUserId.uuidString)")
            print("🎯 [RELATIONSHIP FIX] Marked first_review_completed = true after following (tutorial done)")
            
            // Also update database silently
            Task.detached(priority: .background) {
                try? await SupabaseService.shared.client
                    .from("profiles")
                    .update(["first_review_completed": true])
                    .eq("id", value: currentUserId.uuidString)
                    .execute()
            }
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

        // Update cache
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        cacheStatus(.notFollowing, for: cacheKey)

        // INSTAGRAM-GRADE FIX: Invalidate all related caches immediately
        await MainActor.run {
            SharedDataManager.shared.invalidateFollowingCache()
            SharedDataManager.shared.invalidatePopularCache() // Also clears suggested users
            HomeViewCacheManager.shared.invalidateAllCaches() // Clear feed cache when following changes
        }
        
        // Notify UI to refresh friend-related data
        NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
        
        print("🔧 [RELATIONSHIP FIX] Invalidated caches after unfollowing user: \(userId)")
    }

    func acceptFollowRequest(from followerId: UUID) async throws {
        let currentUserId = try await client.auth.user().id
        
        print("🔄 [RelationshipService] Accepting follow request from: \(followerId)")
        
        _ = try await client
            .from("user_relationships")
            .update(["status": "following"])
            .eq("follower_id", value: followerId)
            .eq("following_id", value: currentUserId)
            .select()
            .execute()
            .value

        // Update cache for the follower's perspective
        let cacheKey = self.cacheKey(currentUserId: followerId, targetUserId: currentUserId)
        cacheStatus(.following, for: cacheKey)

        // NO notification sent to the follower when accepting their request
        // They can now see the profile, but no notification is sent
        print("🔄 [RelationshipService] Follow request accepted - no notification sent to follower")

        // Notify UI to refresh friend-related data
        NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
        
        print("✅ [RelationshipService] Follow request accepted and notification sent")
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
        
        // Update cache for the follower's perspective
        let cacheKey = self.cacheKey(currentUserId: followerId, targetUserId: currentUserId)
        cacheStatus(.notFollowing, for: cacheKey)
        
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
    
    func convertPendingRequestsToFollows() async throws {
        let currentUserId = try await client.auth.user().id
        
        print("🔄 [RelationshipService] Converting pending follow requests to follows for user: \(currentUserId)")
        
        // Get all pending follow requests for the current user
        let pendingRequests: [UserRelationship] = try await client
            .from("user_relationships")
            .select("*")
            .eq("following_id", value: currentUserId)
            .eq("status", value: "pending")
            .execute()
            .value
        
        if pendingRequests.isEmpty {
            print("🔄 [RelationshipService] No pending requests to convert")
            return
        }
        
        print("🔄 [RelationshipService] Found \(pendingRequests.count) pending requests to convert")
        
        // Update all pending requests to following status
        for request in pendingRequests {
            try await client
                .from("user_relationships")
                .update(["status": "following"])
                .eq("follower_id", value: request.followerId)
                .eq("following_id", value: request.followingId)
                .execute()
            
            print("🔄 [RelationshipService] Converted pending request from \(request.followerId) to following (no notification sent)")
        }
        
        // Invalidate cache for all affected relationships
        for request in pendingRequests {
            let cacheKey = self.cacheKey(currentUserId: request.followerId, targetUserId: currentUserId)
            invalidateCache(for: cacheKey)
        }
        
        print("🔄 [RelationshipService] Successfully converted all pending requests to follows")
    }

    func fetchFollowers(for userId: UUID, currentUserId: UUID? = nil) async throws -> [Profile] {
        let followerIds: [UserRelationship] = try await client
            .from("user_relationships")
            .select("*")
            .eq("following_id", value: userId)
            .eq("status", value: "following")
            .execute()
            .value
        
        let ids = followerIds.map { $0.followerId }
        if ids.isEmpty { return [] }

        var profiles: [Profile] = try await client
            .from("profiles")
            .select()
            .in("id", values: ids)
            .execute()
            .value
        
        // Filter out blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            profiles = await filterBlockedUsers(from: profiles, currentUserId: currentUserId)
            profiles = await filterUsersWhoBlockedMe(from: profiles, currentUserId: currentUserId)
        }
        
        return profiles
    }
    
    func fetchFollowing(for userId: UUID, currentUserId: UUID? = nil) async throws -> [Profile] {
        let followingIds: [UserRelationship] = try await client
            .from("user_relationships")
            .select("*")
            .eq("follower_id", value: userId)
            .eq("status", value: "following")
            .execute()
            .value
            
        let ids = followingIds.map { $0.followingId }
        if ids.isEmpty { return [] }

        var profiles: [Profile] = try await client
            .from("profiles")
            .select()
            .in("id", values: ids)
            .execute()
            .value
        
        // Filter out blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            profiles = await filterBlockedUsers(from: profiles, currentUserId: currentUserId)
            profiles = await filterUsersWhoBlockedMe(from: profiles, currentUserId: currentUserId)
        }
        
        return profiles
    }
    
    func getRelationshipStatus(for userId: UUID) async throws -> RelationshipStatus {
        let currentUserId = try await client.auth.user().id
        if currentUserId == userId { return .isSelf }

        // Check cache first
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        if let cachedStatus = getCachedStatus(for: cacheKey) {
            return cachedStatus
        }

        // Check if the current user is following the target user
        let followingResponse: [UserRelationship] = try await client
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .limit(1)
            .execute()
            .value

        let status: RelationshipStatus
        if let relationship = followingResponse.first {
            status = relationship.status
        } else {
            // Check if the target user has a pending follow request to the current user
            let pendingRequestResponse: [UserRelationship] = try await client
                .from("user_relationships")
                .select()
                .eq("follower_id", value: userId)
                .eq("following_id", value: currentUserId)
                .eq("status", value: "pending")
                .limit(1)
                .execute()
                .value
            
            if !pendingRequestResponse.isEmpty {
                status = .hasPendingRequest
            } else {
                status = .notFollowing
            }
        }
        
        // Cache the result
        cacheStatus(status, for: cacheKey)
        
        return status
    }
    
    /// Get relationship status with explicit current user ID (for viewing other profiles)
    func getRelationshipStatus(for userId: UUID, currentUserId: UUID) async throws -> RelationshipStatus {
        if currentUserId == userId { return .isSelf }

        // Check cache first
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        if let cachedStatus = getCachedStatus(for: cacheKey) {
            return cachedStatus
        }

        // Check if the current user is following the target user
        let followingResponse: [UserRelationship] = try await client
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .limit(1)
            .execute()
            .value

        let status: RelationshipStatus
        if let relationship = followingResponse.first {
            status = relationship.status
        } else {
            // Check if the target user has a pending follow request to the current user
            let pendingRequestResponse: [UserRelationship] = try await client
                .from("user_relationships")
                .select()
                .eq("follower_id", value: userId)
                .eq("following_id", value: currentUserId)
                .eq("status", value: "pending")
                .limit(1)
                .execute()
                .value
            
            if !pendingRequestResponse.isEmpty {
                status = .hasPendingRequest
            } else {
                status = .notFollowing
            }
        }
        
        // Cache the result
        cacheStatus(status, for: cacheKey)
        
        return status
    }
    
    /// Batch load relationship statuses for multiple users (optimized for lists)
    func getRelationshipStatuses(for userIds: [UUID]) async throws -> [UUID: RelationshipStatus] {
        let currentUserId = try await client.auth.user().id
        var results: [UUID: RelationshipStatus] = [:]
        var uncachedUserIds: [UUID] = []
        
        // First, check cache for all users
        for userId in userIds {
            if currentUserId == userId {
                results[userId] = .isSelf
            } else {
                let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
                if let cachedStatus = getCachedStatus(for: cacheKey) {
                    results[userId] = cachedStatus
                } else {
                    uncachedUserIds.append(userId)
                }
            }
        }
        
        // If all are cached, return early
        guard !uncachedUserIds.isEmpty else {
            return results
        }
        
        // Batch fetch uncached relationships
        let relationships: [UserRelationship] = try await client
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUserId)
            .in("following_id", values: uncachedUserIds)
            .execute()
            .value
        
        // Process results and cache them
        var relationshipMap: [UUID: RelationshipStatus] = [:]
        for relationship in relationships {
            relationshipMap[relationship.followingId] = relationship.status
        }
        
        // Set status for all uncached users and cache the results
        for userId in uncachedUserIds {
            let status = relationshipMap[userId] ?? .notFollowing
            results[userId] = status
            
            // Cache the result
            let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
            cacheStatus(status, for: cacheKey)
        }
        
        return results
    }
    
    // MARK: - Blocking Filtering
    
    private func filterBlockedUsers(from profiles: [Profile], currentUserId: UUID) async -> [Profile] {
        do {
            let blockedUsers = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedUsers.map { $0.id })
            
            return profiles.filter { profile in
                return !blockedUserIds.contains(profile.id)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
    }
    
    private func filterUsersWhoBlockedMe(from profiles: [Profile], currentUserId: UUID) async -> [Profile] {
        do {
            let usersWhoBlockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentUserId)
            let usersWhoBlockedMeSet = Set(usersWhoBlockedMe)
            
            return profiles.filter { profile in
                guard let profileUserId = UUID(uuidString: profile.id) else { return true }
                return !usersWhoBlockedMeSet.contains(profileUserId)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
    }

    func searchUsers(query: String, currentUserId: UUID? = nil) async throws -> [Profile] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        
        // Fetch profiles where username matches and discovery is enabled.
        // The ->> operator casts the JSONB value to text.
        var profiles: [Profile] = try await client
            .from("profiles")
            .select()
            .ilike("username", value: "%\(query)%")
            .eq("privacy_settings->>show_in_discovery", value: "true")
            .limit(10)
            .execute()
            .value
        
        // Filter out blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            profiles = await filterBlockedUsers(from: profiles, currentUserId: currentUserId)
            profiles = await filterUsersWhoBlockedMe(from: profiles, currentUserId: currentUserId)
        }
        
        return profiles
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

