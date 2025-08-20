import Foundation

class FriendsService {
    static let shared = FriendsService()
    private init() {}

    // MARK: - Fetch Popular Users
    /// Fetch popular users for tastemakers (shows all popular users regardless of follow status)
    func fetchPopularUsers(limit: Int = 50) async throws -> [Profile] {
        let client = SupabaseService.shared.client
        
        // Select profiles without the problematic aggregation
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .limit(limit)
            .execute()
            .value

        // Get current user id. If it fails, return an empty list, not the unfiltered list.
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased() // FIX: Use lowercase for consistent comparison

        // Filter out current user and blocked users (but NOT followed users - tastemakers should show regardless)
        var filtered = profiles.filter { $0.id.lowercased() != currentUserIdString }
        
        // Filter out blocked users
        filtered = await filterBlockedUsers(from: filtered, currentUserId: currentUserId)
        
        // Filter out users who have blocked the current user
        filtered = await filterUsersWhoBlockedMe(from: filtered, currentUserId: currentUserId)
        
        // Sort by tastemaker status first, then by creation date (newer first)
        let sorted = filtered.sorted { profile1, profile2 in
            if (profile1.tastemaker ?? false) != (profile2.tastemaker ?? false) {
                return (profile1.tastemaker ?? false) && !(profile2.tastemaker ?? false)
            }
            return (profile1.created_at ?? "") > (profile2.created_at ?? "")
        }
        return sorted
    }

    /// Fetch popular users for suggestions (excludes users you already follow)
    func fetchPopularUsersForSuggestions(limit: Int = 50) async throws -> [Profile] {
        let relationshipService = RelationshipService.shared
        let client = SupabaseService.shared.client
        
        // Select profiles without the problematic aggregation
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .limit(limit * 2) // Fetch more to account for filtering
            .execute()
            .value

        // Get current user id. If it fails, return an empty list, not the unfiltered list.
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased() // FIX: Use lowercase for consistent comparison

        // Get users the current user is already following (CRITICAL FIX FOR SUGGESTIONS)
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() }) // FIX: Lowercase following IDs too
        
        // Filter out current user, already-followed users, and blocked users
        var filtered = profiles.filter { profile in
            profile.id.lowercased() != currentUserIdString && !followingIds.contains(profile.id.lowercased())
        }
        
        // Filter out blocked users
        filtered = await filterBlockedUsers(from: filtered, currentUserId: currentUserId)
        
        // Filter out users who have blocked the current user
        filtered = await filterUsersWhoBlockedMe(from: filtered, currentUserId: currentUserId)
        
        // Sort by tastemaker status first, then by creation date (newer first)
        let sorted = filtered.sorted { profile1, profile2 in
            if (profile1.tastemaker ?? false) != (profile2.tastemaker ?? false) {
                return (profile1.tastemaker ?? false) && !(profile2.tastemaker ?? false)
            }
            return (profile1.created_at ?? "") > (profile2.created_at ?? "")
        }
        let result = Array(sorted.prefix(limit))
        return result
    }

    // MARK: - Simple People to Follow (DEBUGGING)
    func fetchPeopleToFollowSimple(limit: Int = 15) async throws -> [RecommendedPerson] {
        let client = SupabaseService.shared.client
        let relationshipService = RelationshipService.shared
        
        // Get current user
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased()
        
        // Get users the current user is already following
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() })
        
        // Simple query: get all profiles except current user
        let allProfiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .neq("id", value: currentUserIdString)
            .limit(limit * 3) // Get more to account for filtering
            .execute()
            .value
        
        // Filter out users the current user is already following
        let notFollowing = allProfiles.filter { profile in
            !followingIds.contains(profile.id.lowercased())
        }
        
        // Sort by follower count and take the limit
        let sorted = notFollowing.sorted { profile1, profile2 in
            if (profile1.tastemaker ?? false) != (profile2.tastemaker ?? false) {
                return (profile1.tastemaker ?? false) && !(profile2.tastemaker ?? false)
            }
            return (profile1.created_at ?? "") > (profile2.created_at ?? "")
        }
        let finalProfiles = Array(sorted.prefix(limit))
        
        // Convert to RecommendedPerson objects
        let recommendations = finalProfiles.map { profile in
            RecommendedPerson(
                profile: profile,
                context: .popularCurator,
                contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
            )
        }
        
        return recommendations
    }
    
    // MARK: - Smart People to Follow (NETWORK-BASED)
    func fetchPeopleToFollowSmart(limit: Int = 50) async throws -> [RecommendedPerson] {
        let client = SupabaseService.shared.client
        let relationshipService = RelationshipService.shared
        
        // Get current user
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased()
        
        // Get users the current user is already following
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() })
        
        // If user follows no one, start with popular users
        if followingUsers.isEmpty {
            let popularProfiles = try await fetchPopularUsersForSuggestions(limit: limit)
            return popularProfiles.map { profile in
                RecommendedPerson(
                    profile: profile,
                    context: .popularCurator,
                    contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
                )
            }
        }
        
        // Get friends-of-friends (people that your friends follow)
        var friendsOfFriends: [Profile] = []
        var mutualConnectionCounts: [String: Int] = [:]
        
        // Fetch people that each of your friends follows
        for followingUser in followingUsers.prefix(20) { // Limit to avoid too many API calls
            if let followingUserId = UUID(uuidString: followingUser.id) {
                do {
                    let theirFollowing = try await relationshipService.fetchFollowing(for: followingUserId)
                    for profile in theirFollowing {
                        let profileId = profile.id.lowercased()
                        if profileId != currentUserIdString && !followingIds.contains(profileId) {
                            friendsOfFriends.append(profile)
                            mutualConnectionCounts[profileId, default: 0] += 1
                        }
                    }
                } catch {
                    // Continue if one user fails
                    continue
                }
            }
        }
        
        // Remove duplicates and sort by mutual connection count
        let uniqueFriendsOfFriends = Array(Set(friendsOfFriends.map { $0.id }))
            .compactMap { id in
                friendsOfFriends.first { $0.id == id }
            }
            .sorted { profile1, profile2 in
                let count1 = mutualConnectionCounts[profile1.id.lowercased(), default: 0]
                let count2 = mutualConnectionCounts[profile2.id.lowercased(), default: 0]
                if count1 != count2 {
                    return count1 > count2
                }
                // If same mutual count, prioritize tastemakers
                if (profile1.tastemaker ?? false) != (profile2.tastemaker ?? false) {
                    return (profile1.tastemaker ?? false) && !(profile2.tastemaker ?? false)
                }
                return (profile1.created_at ?? "") > (profile2.created_at ?? "")
            }
        
        // If we don't have enough friends-of-friends, supplement with popular users
        var recommendations: [RecommendedPerson] = []
        
        // Add friends-of-friends with mutual connection context
        for profile in uniqueFriendsOfFriends.prefix(limit * 2 / 3) {
            let mutualCount = mutualConnectionCounts[profile.id.lowercased(), default: 0]
            let context: RecommendationContext = mutualCount > 1 ? .mutualFriends : .popularCurator
            let contextDetails = mutualCount > 1 ? "\(mutualCount) mutual friends" : "Followed by people you follow"
            
            recommendations.append(RecommendedPerson(
                profile: profile,
                context: context,
                contextDetails: contextDetails
            ))
        }
        
        // If we need more recommendations, add popular users
        if recommendations.count < limit {
            let remainingLimit = limit - recommendations.count
            let popularProfiles = try await fetchPopularUsersForSuggestions(limit: remainingLimit * 2)
            
            for profile in popularProfiles.prefix(remainingLimit) {
                // Check if this profile is already in recommendations
                if !recommendations.contains(where: { $0.profile.id == profile.id }) {
                    recommendations.append(RecommendedPerson(
                        profile: profile,
                        context: .popularCurator,
                        contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
                    ))
                }
            }
        }
        
        // If we still don't have enough, get recently active users
        if recommendations.count < limit {
            let remainingLimit = limit - recommendations.count
            let recentlyActive = try await fetchRecentlyActiveUsers(limit: remainingLimit * 2, excludeFollowing: followingUsers.map { $0.id })
            
            for profile in recentlyActive.prefix(remainingLimit) {
                // Check if this profile is already in recommendations
                if !recommendations.contains(where: { $0.profile.id == profile.id }) {
                    recommendations.append(RecommendedPerson(
                        profile: profile,
                        context: .recentlyActive,
                        contextDetails: "Recently active"
                    ))
                }
            }
        }
        
        // Shuffle to avoid predictable ordering and take requested limit
        let shuffled = recommendations.shuffled().prefix(limit)
        return Array(shuffled)
    }
    
    // MARK: - Fallback People to Follow (ULTRA SIMPLE)
    func fetchPeopleToFollowFallback(limit: Int = 15) async throws -> [RecommendedPerson] {
        let client = SupabaseService.shared.client
        let relationshipService = RelationshipService.shared
        
        // Get current user
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased()
        
        // Get users the current user is already following
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() })
        
        // Get profiles, excluding current user and already followed users
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .neq("id", value: currentUserIdString)
            .limit(limit * 3) // Get more to account for filtering
            .execute()
            .value
        
        // Filter out users you already follow
        let notFollowing = profiles.filter { profile in
            !followingIds.contains(profile.id.lowercased())
        }
        

        
        let recommendations = notFollowing.prefix(limit).map { profile in
            RecommendedPerson(
                profile: profile,
                context: .popularCurator,
                contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
            )
        }
        
        return recommendations
    }
    
    // MARK: - Smart People to Follow Algorithm
    func fetchPeopleToFollow(limit: Int = 10) async throws -> [RecommendedPerson] {
        let relationshipService = RelationshipService.shared
        let client = SupabaseService.shared.client
        
        // Get current user and their following count
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingCount = followingUsers.count
        
        var recommendedPeople: [RecommendedPerson] = []
        
        switch followingCount {
        case 0...5:
            // New users: Bootstrap with popular tastemakers (but exclude already followed)
            let popularProfiles = try await fetchPopularUsersForSuggestions(limit: limit)
            recommendedPeople = popularProfiles.map { profile in
                RecommendedPerson(
                    profile: profile,
                    context: .popularCurator,
                    contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
                )
            }
            
        case 6...15:
            // Growing network: Mix popular curators + friends-of-friends
            let popularLimit = max(1, limit / 3) // ~33% popular
            let friendsLimit = limit - popularLimit // ~67% friends-of-friends
            
            async let popularProfiles = fetchPopularUsersForSuggestions(limit: popularLimit * 2) // Fetch more to account for filtering
            async let suggestedProfiles = fetchSuggestedUsers(limit: friendsLimit)
            
            let (popular, suggested) = try await (popularProfiles, suggestedProfiles)
            
            // Add popular curators
            let popularRecommendations = popular.prefix(popularLimit).map { profile in
                RecommendedPerson(
                    profile: profile,
                    context: .popularCurator,
                    contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
                )
            }
            
            // Add friends-of-friends with mutual context
            let friendsRecommendations = await withTaskGroup(of: RecommendedPerson?.self, returning: [RecommendedPerson].self) { group in
                for profile in suggested.prefix(friendsLimit) {
                    group.addTask {
                        let mutualCount = await self.getMutualFriendsCount(
                            currentUserId: currentUserId,
                            targetUserId: profile.id,
                            followingUsers: followingUsers
                        )
                        return RecommendedPerson(
                            profile: profile,
                            context: .mutualFriends,
                            contextDetails: mutualCount > 0 ? "\(mutualCount) mutual friends" : "Suggested for you"
                        )
                    }
                }
                
                var results: [RecommendedPerson] = []
                for await result in group {
                    if let result = result {
                        results.append(result)
                    }
                }
                return results
            }
            
            recommendedPeople = popularRecommendations + friendsRecommendations
            
        default:
            // Established users: Mostly friends-of-friends + recently active
            let friendsLimit = max(1, (limit * 2) / 3) // ~67% friends-of-friends
            let activeLimit = limit - min(friendsLimit, limit - 1) // ~33% recently active
            
            async let suggestedProfiles = fetchSuggestedUsers(limit: friendsLimit)
            async let recentlyActiveProfiles = fetchRecentlyActiveUsers(limit: activeLimit, excludeFollowing: followingUsers.map { $0.id })
            
            let (suggested, recentlyActive) = try await (suggestedProfiles, recentlyActiveProfiles)
            
            // Add friends-of-friends
            let friendsRecommendations = await withTaskGroup(of: RecommendedPerson?.self, returning: [RecommendedPerson].self) { group in
                for profile in suggested.prefix(friendsLimit) {
                    group.addTask {
                        let mutualCount = await self.getMutualFriendsCount(
                            currentUserId: currentUserId,
                            targetUserId: profile.id,
                            followingUsers: followingUsers
                        )
                        return RecommendedPerson(
                            profile: profile,
                            context: .mutualFriends,
                            contextDetails: mutualCount > 0 ? "\(mutualCount) mutual friends" : "In your network"
                        )
                    }
                }
                
                var results: [RecommendedPerson] = []
                for await result in group {
                    if let result = result {
                        results.append(result)
                    }
                }
                return results
            }
            
            // Add recently active users
            let activeRecommendations = recentlyActive.prefix(activeLimit).map { profile in
                RecommendedPerson(
                    profile: profile,
                    context: .recentlyActive,
                    contextDetails: "Recently active"
                )
            }
            
            recommendedPeople = friendsRecommendations + activeRecommendations
        }
        
        // Shuffle to avoid predictable ordering and take requested limit
        let shuffled = recommendedPeople.shuffled().prefix(limit)
        return Array(shuffled)
    }
    
    // MARK: - Optimized People to Follow Algorithm (PERF OPTIMIZATION)
    func fetchPeopleToFollowOptimized(limit: Int = 10) async throws -> [RecommendedPerson] {
        let client = SupabaseService.shared.client
        let relationshipService = RelationshipService.shared
        
        // Get current user
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased()
        
        // Get users the current user is already following
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() })
        
        // PERF OPTIMIZATION: Use a single optimized query but exclude already followed users
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .neq("id", value: currentUserIdString)
            .limit(limit * 5) // Fetch more to account for filtering
            .order("created_at", ascending: false)
            .execute()
            .value
        
        // PERF OPTIMIZATION: Filter out users the current user is already following
        let filteredProfiles = profiles.filter { profile in
            !followingIds.contains(profile.id.lowercased())
        }
        
        // Apply additional filtering
        let blockedFiltered = await filterBlockedUsers(from: filteredProfiles, currentUserId: currentUserId)
        let finalProfiles = await filterUsersWhoBlockedMe(from: blockedFiltered, currentUserId: currentUserId)
        
        // PERF OPTIMIZATION: Create recommendations with simple context
        let recommendations = finalProfiles.prefix(limit).map { profile in
            RecommendedPerson(
                profile: profile,
                context: .popularCurator,
                contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
            )
        }
        
        return Array(recommendations)
    }
    
    // MARK: - Comprehensive People to Follow
    
    /// Get a comprehensive list of people to follow using multiple strategies
    func fetchComprehensiveRecommendations(limit: Int = 50) async throws -> [RecommendedPerson] {
        let client = SupabaseService.shared.client
        let relationshipService = RelationshipService.shared
        
        // Get current user
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased()
        
        // Get users the current user is already following
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() })
        
        var allRecommendations: [RecommendedPerson] = []
        
        // Strategy 1: Friends-of-friends (highest priority)
        if !followingUsers.isEmpty {
            let friendsOfFriends = try await getFriendsOfFriends(
                currentUserId: currentUserId,
                followingUsers: followingUsers,
                followingIds: followingIds,
                limit: limit / 2
            )
            allRecommendations.append(contentsOf: friendsOfFriends)
        }
        
        // Strategy 2: Popular tastemakers
        if allRecommendations.count < limit {
            let popularLimit = limit - allRecommendations.count
            let popularProfiles = try await fetchPopularUsersForSuggestions(limit: popularLimit * 2)
            
            for profile in popularProfiles {
                if !allRecommendations.contains(where: { $0.profile.id == profile.id }) {
                    allRecommendations.append(RecommendedPerson(
                        profile: profile,
                        context: .popularCurator,
                        contextDetails: profile.tastemaker == true ? "Tastemaker" : "Popular"
                    ))
                }
                if allRecommendations.count >= limit { break }
            }
        }
        
        // Strategy 3: Recently active users
        if allRecommendations.count < limit {
            let remainingLimit = limit - allRecommendations.count
            let recentlyActive = try await fetchRecentlyActiveUsers(limit: remainingLimit * 2, excludeFollowing: followingUsers.map { $0.id })
            
            for profile in recentlyActive {
                if !allRecommendations.contains(where: { $0.profile.id == profile.id }) {
                    allRecommendations.append(RecommendedPerson(
                        profile: profile,
                        context: .recentlyActive,
                        contextDetails: "Recently active"
                    ))
                }
                if allRecommendations.count >= limit { break }
            }
        }
        
        // Strategy 4: New users (if we still need more)
        if allRecommendations.count < limit {
            let remainingLimit = limit - allRecommendations.count
            let newUsers = try await fetchNewUsers(limit: remainingLimit * 2, excludeFollowing: followingIds)
            
            for profile in newUsers {
                if !allRecommendations.contains(where: { $0.profile.id == profile.id }) {
                    allRecommendations.append(RecommendedPerson(
                        profile: profile,
                        context: .popularCurator,
                        contextDetails: "New user"
                    ))
                }
                if allRecommendations.count >= limit { break }
            }
        }
        
        // Shuffle and return
        return Array(allRecommendations.shuffled().prefix(limit))
    }
    
    // MARK: - Network Statistics
    
    /// Get statistics about the user's network for better recommendations
    func getNetworkStatistics() async throws -> NetworkStatistics {
        let client = SupabaseService.shared.client
        let relationshipService = RelationshipService.shared
        
        // Get current user
        guard let currentUserId = try? await client.auth.user().id else { 
            return NetworkStatistics(totalUsers: 0, followingCount: 0, availableCount: 0, networkDensity: 0.0)
        }
        let currentUserIdString = currentUserId.uuidString.lowercased()
        
        // Get total users count
        let totalUsers: Int = try await client.database
            .from("profiles")
            .select("*", head: true, count: .exact)
            .neq("id", value: currentUserIdString)
            .execute()
            .count ?? 0
        
        // Get following count
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingCount = followingUsers.count
        
        // Calculate available count
        let availableCount = max(0, totalUsers - followingCount)
        
        // Calculate network density (percentage of total users they follow)
        let networkDensity = totalUsers > 0 ? Double(followingCount) / Double(totalUsers) : 0.0
        
        return NetworkStatistics(
            totalUsers: totalUsers,
            followingCount: followingCount,
            availableCount: availableCount,
            networkDensity: networkDensity
        )
    }
    
    // MARK: - Get Available Users Count
    
    /// Get the total count of users available to follow (excluding current user and already followed)
    func getAvailableUsersCount() async throws -> Int {
        let stats = try await getNetworkStatistics()
        return stats.availableCount
    }
    
    // MARK: - Helper Methods
    
    private func getMutualFriendsCount(currentUserId: UUID, targetUserId: String, followingUsers: [Profile]) async -> Int {
        do {
            guard let targetUUID = UUID(uuidString: targetUserId) else { return 0 }
            let targetFollowing = try await RelationshipService.shared.fetchFollowing(for: targetUUID)
            let currentFollowingIds = Set(followingUsers.map { $0.id })
            let targetFollowingIds = Set(targetFollowing.map { $0.id })
            return currentFollowingIds.intersection(targetFollowingIds).count
        } catch {
            return 0
        }
    }
    
    private func getFriendsOfFriends(
        currentUserId: UUID,
        followingUsers: [Profile],
        followingIds: Set<String>,
        limit: Int
    ) async throws -> [RecommendedPerson] {
        var friendsOfFriends: [Profile] = []
        var mutualConnectionCounts: [String: Int] = [:]
        
        // Fetch people that each of your friends follows
        for followingUser in followingUsers.prefix(20) { // Limit to avoid too many API calls
            if let followingUserId = UUID(uuidString: followingUser.id) {
                do {
                    let theirFollowing = try await RelationshipService.shared.fetchFollowing(for: followingUserId)
                    for profile in theirFollowing {
                        let profileId = profile.id.lowercased()
                        if profileId != currentUserId.uuidString.lowercased() && !followingIds.contains(profileId) {
                            friendsOfFriends.append(profile)
                            mutualConnectionCounts[profileId, default: 0] += 1
                        }
                    }
                } catch {
                    // Continue if one user fails
                    continue
                }
            }
        }
        
        // Remove duplicates and sort by mutual connection count
        let uniqueFriendsOfFriends = Array(Set(friendsOfFriends.map { $0.id }))
            .compactMap { id in
                friendsOfFriends.first { $0.id == id }
            }
            .sorted { profile1, profile2 in
                let count1 = mutualConnectionCounts[profile1.id.lowercased(), default: 0]
                let count2 = mutualConnectionCounts[profile2.id.lowercased(), default: 0]
                if count1 != count2 {
                    return count1 > count2
                }
                // If same mutual count, prioritize tastemakers
                if (profile1.tastemaker ?? false) != (profile2.tastemaker ?? false) {
                    return (profile1.tastemaker ?? false) && !(profile2.tastemaker ?? false)
                }
                return (profile1.created_at ?? "") > (profile2.created_at ?? "")
            }
        
        // Convert to RecommendedPerson objects
        return uniqueFriendsOfFriends.prefix(limit).map { profile in
            let mutualCount = mutualConnectionCounts[profile.id.lowercased(), default: 0]
            let context: RecommendationContext = mutualCount > 1 ? .mutualFriends : .popularCurator
            let contextDetails = mutualCount > 1 ? "\(mutualCount) mutual friends" : "Followed by people you follow"
            
            return RecommendedPerson(
                profile: profile,
                context: context,
                contextDetails: contextDetails
            )
        }
    }
    
    private func fetchNewUsers(limit: Int, excludeFollowing: Set<String>) async throws -> [Profile] {
        let client = SupabaseService.shared.client
        
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .limit(limit * 2)
            .order("created_at", ascending: false)
            .execute()
            .value
        
        // Filter out already followed users
        let filtered = profiles.filter { profile in
            !excludeFollowing.contains(profile.id.lowercased())
        }
        
        return Array(filtered.prefix(limit))
    }
    
    private func fetchRecentlyActiveUsers(limit: Int, excludeFollowing: [String]) async throws -> [Profile] {
        let client = SupabaseService.shared.client
        
        // Get users who have been active in the last 7 days (posted reviews or discoveries)
        let oneWeekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let formatter = ISO8601DateFormatter()
        let oneWeekAgoString = formatter.string(from: oneWeekAgo)
        
        // Get recently active user IDs from reviews and discoveries
        async let recentReviewersTask: [String] = {
            do {
                let reviews: [UserFavorite] = try await client.database
                    .from("reviews")
                    .select("user_id")
                    .gte("created_at", value: oneWeekAgoString)
                    .limit(limit * 3)
                    .execute()
                    .value
                return reviews.map { $0.userId }
            } catch {
                return []
            }
        }()
        
        async let recentDiscoverersTask: [String] = {
            do {
                let discoveries: [Discovery] = try await client.database
                    .from("discoveries")
                    .select("user_id")
                    .gte("created_at", value: oneWeekAgoString)
                    .limit(limit * 3)
                    .execute()
                    .value
                return discoveries.map { $0.userId }
            } catch {
                return []
            }
        }()
        
        let (reviewerIds, discovererIds) = await (recentReviewersTask, recentDiscoverersTask)
        let activeUserIds = Array(Set(reviewerIds + discovererIds))
            .filter { !excludeFollowing.contains($0) }
            .prefix(limit * 2)
        
        guard !activeUserIds.isEmpty else { return [] }
        
        // Fetch profiles for active users
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select()
            .in("id", values: Array(activeUserIds))
            .execute()
            .value
        
        // Filter out current user and already following users
        guard let currentUserId = try? await client.auth.user().id else { 
            return Array(profiles.prefix(limit))
        }
        
        let filtered = profiles.filter { profile in
            return profile.id.lowercased() != currentUserId.uuidString.lowercased() && !excludeFollowing.contains(profile.id)
        }
        
        return Array(filtered.prefix(limit))
    }
    
    // MARK: - Deprecated
    func fetchContactsOnSnare() async throws -> [Profile] {
        // Deprecated - use fetchPeopleToFollow instead
        return []
    }

    // MARK: - Fetch Suggested Users (Friends-of-Friends)
    func fetchSuggestedUsers(limit: Int = 20) async throws -> [Profile] {
        let relationshipService = RelationshipService.shared
        let client = SupabaseService.shared.client

        // Get current user id
        guard let currentUserId = try? await client.auth.user().id else { return [] }

        // Fetch first-degree following
        let firstDegree = try await relationshipService.fetchFollowing(for: currentUserId)
        if firstDegree.isEmpty { return [] }

        // Parallel fetch second-degree followings
        var secondDegreeMap: [String: Int] = [:] // profile id -> count occurrences

        await withTaskGroup(of: [Profile].self) { group in
            for profile in firstDegree {
                group.addTask {
                    if let uuid = UUID(uuidString: profile.id) {
                        return (try? await relationshipService.fetchFollowing(for: uuid)) ?? []
                    }
                    return []
                }
            }

            for await list in group {
                for p in list {
                    secondDegreeMap[p.id.lowercased(), default: 0] += 1 // FIX: Use lowercase keys
                }
            }
        }

        // Get all users the current user is following (to exclude them from suggestions)
        let followingIds = Set(firstDegree.map { $0.id.lowercased() }) // FIX: Lowercase comparison
        let currentUserIdString = currentUserId.uuidString.lowercased() // FIX: Lowercase comparison
        var suggestions: [Profile] = []

        if !secondDegreeMap.isEmpty {
            // Fetch profile data for candidate ids sorted by count
            let sortedIds = secondDegreeMap.sorted { $0.value > $1.value }
                .compactMap { $0.key }
                .filter { $0.lowercased() != currentUserIdString && !followingIds.contains($0.lowercased()) }
                .prefix(limit)

            if !sortedIds.isEmpty {
                suggestions = try await client.database
                    .from("profiles")
                    .select()
                    .in("id", values: Array(sortedIds))
                    .execute()
                    .value
                
                // Double-check to filter out self and already-following users from final results
                suggestions = suggestions.filter { $0.id != currentUserIdString && !followingIds.contains($0.id) }
            }
        }

        // Fallback: if fewer than limit suggestions, fetch additional popular users not followed yet
        if suggestions.count < limit {
            let popularExtras: [Profile] = try await fetchPopularUsersForSuggestions(limit: limit * 2)
            for p in popularExtras where suggestions.count < limit {
                if !suggestions.contains(where: { $0.id == p.id }) {
                    suggestions.append(p)
                }
            }
        }
        
        // Filter out users with pending follow requests
        suggestions = await filterPendingFollowRequests(from: suggestions, currentUserId: currentUserId)

        // Filter out blocked users from suggestions
        suggestions = await filterBlockedUsers(from: suggestions, currentUserId: currentUserId)
        
        // Filter out users who have blocked the current user
        suggestions = await filterUsersWhoBlockedMe(from: suggestions, currentUserId: currentUserId)

        return suggestions
    }
    
    // MARK: - Block Filtering
    
    /// Filter out profiles from users that the current user has blocked
    private func filterBlockedUsers(from profiles: [Profile], currentUserId: UUID) async -> [Profile] {
        var filteredProfiles = profiles
        
        // Get all users that the current user has blocked
        do {
            let blockedProfiles = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedProfiles.compactMap { UUID(uuidString: $0.id) })
            
            // Filter out profiles from blocked users
            filteredProfiles = profiles.filter { profile in
                guard let profileUserId = UUID(uuidString: profile.id) else { return true }
                return !blockedUserIds.contains(profileUserId)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
        
        return filteredProfiles
    }
    
    /// Filter out profiles from users who have blocked the current user
    private func filterUsersWhoBlockedMe(from profiles: [Profile], currentUserId: UUID) async -> [Profile] {
        var filteredProfiles = profiles
        
        // Get all users who have blocked the current user
        do {
            let usersWhoBlockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentUserId)
            let usersWhoBlockedMeSet = Set(usersWhoBlockedMe)
            
            // Filter out profiles from users who have blocked the current user
            filteredProfiles = profiles.filter { profile in
                guard let profileUserId = UUID(uuidString: profile.id) else { return true }
                return !usersWhoBlockedMeSet.contains(profileUserId)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
        
        return filteredProfiles
    }
    
    /// Filter out profiles from users with pending follow requests
    private func filterPendingFollowRequests(from profiles: [Profile], currentUserId: UUID) async -> [Profile] {
        var filteredProfiles = profiles
        
        do {
            // Get all users with pending follow requests from the current user
            let pendingRequests: [UserRelationship] = try await SupabaseService.shared.client
                .from("user_relationships")
                .select("following_id")
                .eq("follower_id", value: currentUserId.uuidString)
                .eq("status", value: "pending")
                .execute()
                .value
            
            let pendingUserIds = Set(pendingRequests.map { $0.followingId })
            
            // Filter out profiles from users with pending follow requests
            filteredProfiles = profiles.filter { profile in
                guard let profileUserId = UUID(uuidString: profile.id) else { return true }
                return !pendingUserIds.contains(profileUserId)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
        
        return filteredProfiles
    }

    // MARK: - All Users Not Following
    /// Fetch all users that the current user is NOT following (for "See All" in Friends view)
    func fetchAllUsersNotFollowing(limit: Int = 1000) async throws -> [Profile] {
        let client = SupabaseService.shared.client
        let relationshipService = RelationshipService.shared
        
        // Get current user id. If it fails, return an empty list to avoid exposing unfiltered data.
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased()
        
        // Get users the current user is already following
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() })
        
        // Basic pull of profiles
        var profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .limit(limit)
            .execute()
            .value
        
        // Exclude current user and users already being followed
        profiles.removeAll { profile in
            let profileId = profile.id.lowercased()
            return profileId == currentUserIdString || followingIds.contains(profileId)
        }
        
        // Apply block-based filtering
        profiles = await filterBlockedUsers(from: profiles, currentUserId: currentUserId)
        profiles = await filterUsersWhoBlockedMe(from: profiles, currentUserId: currentUserId)
        
        // Sort alphabetically by display name then username for a predictable list
        let sorted = profiles.sorted { lhs, rhs in
            let lName = lhs.displayName ?? lhs.username ?? ""
            let rName = rhs.displayName ?? rhs.username ?? ""
            return lName.localizedCaseInsensitiveCompare(rName) == .orderedAscending
        }
        
        return sorted
    }
} 