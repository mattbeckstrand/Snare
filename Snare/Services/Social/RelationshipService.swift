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

actor RelationshipService {
    static let shared = RelationshipService()
    
    private var client: SupabaseClient?
    
    private func getClient() async -> SupabaseClient {
        if let client = self.client {
            return client
        }
        let client = await SupabaseService.shared.client
        self.client = client
        return client
    }
    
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

    func follow(userId: UUID) async throws {
        let client = await getClient()
        let currentUserId = try await client.auth.user().id

        // PERF OPTIMIZATION: Run validation queries in parallel using Task with explicit types
        let existingRelationshipTask = Task<[UserRelationship], Error> {
            try await client.from("user_relationships")
                .select()
                .eq("follower_id", value: currentUserId)
                .eq("following_id", value: userId)
                .limit(1)
                .execute()
                .value
        }
        
        let targetProfileTask = Task<[Profile], Error> {
            try await client.from("profiles")
                .select()
                .eq("id", value: userId.uuidString)
                .limit(1)
                .execute()
                .value
        }
        
        // Wait for both queries to complete
        let (existingRelationship, targetProfile) = try await (existingRelationshipTask.value, targetProfileTask.value)

        if !existingRelationship.isEmpty {
            throw RelationshipActionError.alreadyExists
        }
        
        if let profile = targetProfile.first {
            let allowsFollowRequests = profile.privacy_settings?.allow_follow_requests ?? true
            if !allowsFollowRequests {
                throw RelationshipActionError.alreadyExists
            }
        }
        
        // Determine relationship status based on target user's privacy setting
        let targetUserIsPrivate = targetProfile.first?.privacy_settings?.is_private_account ?? false
        let status: RelationshipStatus = targetUserIsPrivate ? .pending : .following
        let relationship = UserRelationship(followerId: currentUserId, followingId: userId, status: status)
        
        // PERF OPTIMIZATION: Insert relationship (critical operation)
        try await client
            .from("user_relationships")
            .insert(relationship)
            .execute()

        // PERF OPTIMIZATION: Update cache immediately for instant UI feedback
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        cacheStatus(status, for: cacheKey)
        
        // PERF OPTIMIZATION: Post notification immediately for UI updates
        await MainActor.run {
            NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
            
            // Analytics: User followed
            Analytics.shared.capture(.userFollowed, properties: [
                "target_user_id": userId.uuidString,
                "relationship_status": status.rawValue,
                "is_private_account": targetUserIsPrivate
            ])
        }

        // PERF OPTIMIZATION: Defer non-critical operations to background
        Task.detached(priority: .utility) {
            await self.performFollowBackgroundTasks(
                currentUserId: currentUserId,
                targetUserId: userId,
                targetUserIsPrivate: targetUserIsPrivate,
                status: status
            )
            // Invalidate following users related caches
            await MainActor.run {
                let uid = currentUserId.uuidString
                CacheService.shared.remove(for: "homeview_following_users_cache_\(uid)")
            }
        }
    }
    
    // PERF OPTIMIZATION: Separate background tasks to avoid blocking the main follow operation
    private func performFollowBackgroundTasks(
        currentUserId: UUID,
        targetUserId: UUID,
        targetUserIsPrivate: Bool,
        status: RelationshipStatus
    ) async {
        let client = await getClient()
        do {
            // Get follower profile for notification (background task)
            let followerProfile: [Profile] = try await client.from("profiles")
                .select()
                .eq("id", value: currentUserId)
                .execute()
                .value
            
            if let profile = followerProfile.first {
                let followerName = profile.displayName ?? profile.username ?? "Someone"
                
                // Send notification (background task)
                if targetUserIsPrivate {
                    await SocialNotificationService.shared.sendFollowRequestNotification(
                        to: targetUserId.uuidString,
                        from: followerName,
                        requesterId: currentUserId.uuidString
                    )
                } else {
                    await SocialNotificationService.shared.sendFollowNotification(
                        to: targetUserId.uuidString,
                        from: followerName,
                        followerId: currentUserId.uuidString
                    )
                }
            }
            
            // PERF OPTIMIZATION: Batch cache invalidation in background
            await MainActor.run {
                SharedDataManager.shared.invalidateFollowingCache()
                SharedDataManager.shared.invalidatePopularCache()
                HomeViewCacheManager.shared.invalidateAllCaches()
            }
        } catch {
            // Log error but don't fail the follow operation
            // Background follow tasks failed
        }
    }
    
    func unfollow(userId: UUID) async throws {
        let client = await getClient()
        let currentUserId = try await client.auth.user().id
        
        // PERF OPTIMIZATION: Delete relationship (critical operation)
        try await client
            .from("user_relationships")
            .delete()
            .eq("follower_id", value: currentUserId)
            .eq("following_id", value: userId)
            .execute()

        // PERF OPTIMIZATION: Update cache immediately for instant UI feedback
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        cacheStatus(.notFollowing, for: cacheKey)
        
        // PERF OPTIMIZATION: Post notification immediately for UI updates
        await MainActor.run {
            NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
        }

        // PERF OPTIMIZATION: Defer cache invalidation to background
        Task.detached(priority: .utility) {
            await MainActor.run {
                SharedDataManager.shared.invalidateFollowingCache()
                SharedDataManager.shared.invalidatePopularCache()
                HomeViewCacheManager.shared.invalidateAllCaches()
                let uid = currentUserId.uuidString
                CacheService.shared.remove(for: "homeview_following_users_cache_\(uid)")
            }
        }
    }

    func acceptFollowRequest(from followerId: UUID) async throws {
        let client = await getClient()
        let currentUserId = try await client.auth.user().id
        
        // PERF OPTIMIZATION: Update relationship status (critical operation)
        try await client
            .from("user_relationships")
            .update(["status": "following"])
            .eq("follower_id", value: followerId)
            .eq("following_id", value: currentUserId)
            .select()
            .execute()

        // PERF OPTIMIZATION: Update cache immediately for instant UI feedback
        let cacheKey = self.cacheKey(currentUserId: followerId, targetUserId: currentUserId)
        cacheStatus(.following, for: cacheKey)

        // PERF OPTIMIZATION: Post notification immediately for UI updates
        await MainActor.run {
            NotificationCenter.default.post(name: .friendsDataChanged, object: nil)
        }
        
        // PERF OPTIMIZATION: Defer cache invalidation to background
        Task.detached(priority: .utility) {
            await MainActor.run {
                SharedDataManager.shared.invalidateFollowingCache()
                SharedDataManager.shared.invalidatePopularCache()
                HomeViewCacheManager.shared.invalidateAllCaches()
                let uid = currentUserId.uuidString
                CacheService.shared.remove(for: "homeview_following_users_cache_\(uid)")
            }
        }
    }
    
    func declineFollowRequest(from followerId: UUID) async throws {
        let client = await getClient()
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
        let client = await getClient()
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
        let client = await getClient()
        let currentUserId = try await client.auth.user().id
        
        // Get all pending follow requests for the current user
        let pendingRequests: [UserRelationship] = try await client
            .from("user_relationships")
            .select("*")
            .eq("following_id", value: currentUserId)
            .eq("status", value: "pending")
            .execute()
            .value
        
        if pendingRequests.isEmpty {
            return
        }
        
        // Update all pending requests to following status
        for request in pendingRequests {
            try await client
                .from("user_relationships")
                .update(["status": "following"])
                .eq("follower_id", value: request.followerId)
                .eq("following_id", value: request.followingId)
                .execute()
            
        }
        
        // Invalidate cache for all affected relationships
        for request in pendingRequests {
            let cacheKey = self.cacheKey(currentUserId: request.followerId, targetUserId: currentUserId)
            invalidateCache(for: cacheKey)
        }
        
    }

    func fetchFollowers(for userId: UUID, currentUserId: UUID? = nil) async throws -> [Profile] {
        let client = await getClient()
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
        let client = await getClient()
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
        let client = await getClient()
        let currentUserId = try await client.auth.user().id
        if currentUserId == userId { return .isSelf }

        // Check cache first
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        if let cachedStatus = getCachedStatus(for: cacheKey) {
            return cachedStatus
        }

        // PERF OPTIMIZATION: Run both queries in parallel using Task with explicit types
        let followingResponseTask = Task<[UserRelationship], Error> {
            try await client
                .from("user_relationships")
                .select()
                .eq("follower_id", value: currentUserId)
                .eq("following_id", value: userId)
                .limit(1)
                .execute()
                .value
        }
        
        let pendingRequestResponseTask = Task<[UserRelationship], Error> {
            try await client
                .from("user_relationships")
                .select()
                .eq("follower_id", value: userId)
                .eq("following_id", value: currentUserId)
                .eq("status", value: "pending")
                .limit(1)
                .execute()
                .value
        }

        let (followingResponse, pendingRequestResponse) = try await (followingResponseTask.value, pendingRequestResponseTask.value)

        let status: RelationshipStatus
        if let relationship = followingResponse.first {
            status = relationship.status
        } else if !pendingRequestResponse.isEmpty {
            status = .hasPendingRequest
        } else {
            status = .notFollowing
        }
        
        // Cache the result
        cacheStatus(status, for: cacheKey)
        
        return status
    }
    
    /// Get relationship status with explicit current user ID (for viewing other profiles)
    func getRelationshipStatus(for userId: UUID, currentUserId: UUID) async throws -> RelationshipStatus {
        let client = await getClient()
        if currentUserId == userId { return .isSelf }

        // Check cache first
        let cacheKey = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        if let cachedStatus = getCachedStatus(for: cacheKey) {
            return cachedStatus
        }

        // PERF OPTIMIZATION: Run both queries in parallel using Task with explicit types
        let followingResponseTask = Task<[UserRelationship], Error> {
            try await client
                .from("user_relationships")
                .select()
                .eq("follower_id", value: currentUserId)
                .eq("following_id", value: userId)
                .limit(1)
                .execute()
                .value
        }
        
        let pendingRequestResponseTask = Task<[UserRelationship], Error> {
            try await client
                .from("user_relationships")
                .select()
                .eq("follower_id", value: userId)
                .eq("following_id", value: currentUserId)
                .eq("status", value: "pending")
                .limit(1)
                .execute()
                .value
        }

        let (followingResponse, pendingRequestResponse) = try await (followingResponseTask.value, pendingRequestResponseTask.value)

        let status: RelationshipStatus
        if let relationship = followingResponse.first {
            status = relationship.status
        } else if !pendingRequestResponse.isEmpty {
            status = .hasPendingRequest
        } else {
            status = .notFollowing
        }
        
        // Cache the result
        cacheStatus(status, for: cacheKey)
        
        return status
    }
    
    // MARK: - Fresh status (bypass cache)
    
    /// Bypass cache and fetch a fresh relationship status for the current user -> target user
    func getRelationshipStatusFresh(for userId: UUID) async throws -> RelationshipStatus {
        let client = await getClient()
        let currentUserId = try await client.auth.user().id
        let key = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        invalidateCache(for: key)
        return try await getRelationshipStatus(for: userId)
    }
    
    /// Bypass cache and fetch a fresh relationship status for an explicit current user -> target user
    func getRelationshipStatusFresh(for userId: UUID, currentUserId: UUID) async throws -> RelationshipStatus {
        let key = self.cacheKey(currentUserId: currentUserId, targetUserId: userId)
        invalidateCache(for: key)
        return try await getRelationshipStatus(for: userId, currentUserId: currentUserId)
    }
    
    /// Batch load relationship statuses for multiple users (optimized for lists)
    func getRelationshipStatuses(for userIds: [UUID]) async throws -> [UUID: RelationshipStatus] {
        // Requesting relationship statuses for users
        let client = await getClient()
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
        
        // Returning relationship statuses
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
        let client = await getClient()
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        
        // Simple search by username and display_name
        let profiles: [Profile] = try await client
            .from("profiles")
            .select("*")
            .or("username.ilike.%\(query)%,display_name.ilike.%\(query)%")
            .limit(20)
            .execute()
            .value
        

        
        // Sort by relevance (exact matches first, then partial matches)
        let sortedProfiles = profiles.sorted { profile1, profile2 in
            let queryLower = query.lowercased()
            let username1 = profile1.username?.lowercased() ?? ""
            let username2 = profile2.username?.lowercased() ?? ""
            let displayName1 = profile1.display_name?.lowercased() ?? ""
            let displayName2 = profile2.display_name?.lowercased() ?? ""
            
            // Check for exact matches first
            let exactMatch1 = username1 == queryLower || displayName1 == queryLower
            let exactMatch2 = username2 == queryLower || displayName2 == queryLower
            
            if exactMatch1 != exactMatch2 {
                return exactMatch1 && !exactMatch2
            }
            
            // Then check for starts with
            let startsWith1 = username1.hasPrefix(queryLower) || displayName1.hasPrefix(queryLower)
            let startsWith2 = username2.hasPrefix(queryLower) || displayName2.hasPrefix(queryLower)
            
            if startsWith1 != startsWith2 {
                return startsWith1 && !startsWith2
            }
            
            // Finally, sort by username
            return username1 < username2
        }
        
        // Filter out blocked users if currentUserId is provided
        var finalProfiles = sortedProfiles
        if let currentUserId = currentUserId {
            finalProfiles = await filterBlockedUsers(from: finalProfiles, currentUserId: currentUserId)
            finalProfiles = await filterUsersWhoBlockedMe(from: finalProfiles, currentUserId: currentUserId)
        }
        

        return Array(finalProfiles.prefix(10))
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
