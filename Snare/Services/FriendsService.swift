import Foundation

class FriendsService {
    static let shared = FriendsService()
    private init() {}

    // MARK: - Fetch Popular Users
    /// Fetch popular users for tastemakers (shows all popular users regardless of follow status)
    func fetchPopularUsers(limit: Int = 50) async throws -> [Profile] {
        let client = SupabaseService.shared.client
        
        // Select profiles with aggregated follower_count and order descending
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*, follower_count:user_relationships!following_id(count)")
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
        
        let sorted = filtered.sorted { ($0.followerCount ?? 0) > ($1.followerCount ?? 0) }
        print("🔧 [TASTEMAKERS] Returning \(sorted.count) popular users for tastemakers (shows all regardless of follow status)")
        return sorted
    }

    /// Fetch popular users for suggestions (excludes users you already follow)
    func fetchPopularUsersForSuggestions(limit: Int = 50) async throws -> [Profile] {
        let relationshipService = RelationshipService.shared
        let client = SupabaseService.shared.client
        
        // Select profiles with aggregated follower_count and order descending
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*, follower_count:user_relationships!following_id(count)")
            .limit(limit * 2) // Fetch more to account for filtering
            .execute()
            .value

        // Get current user id. If it fails, return an empty list, not the unfiltered list.
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let currentUserIdString = currentUserId.uuidString.lowercased() // FIX: Use lowercase for consistent comparison

        // Get users the current user is already following (CRITICAL FIX FOR SUGGESTIONS)
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingIds = Set(followingUsers.map { $0.id.lowercased() }) // FIX: Lowercase following IDs too
        
        print("🔧 [SUGGESTIONS] Filtering out \(followingIds.count) already-followed users from \(profiles.count) total profiles")

        // Filter out current user, already-followed users, and blocked users
        var filtered = profiles.filter { profile in
            profile.id.lowercased() != currentUserIdString && !followingIds.contains(profile.id.lowercased())
        }
        
        // Filter out blocked users
        filtered = await filterBlockedUsers(from: filtered, currentUserId: currentUserId)
        
        // Filter out users who have blocked the current user
        filtered = await filterUsersWhoBlockedMe(from: filtered, currentUserId: currentUserId)
        
        let sorted = filtered.sorted { ($0.followerCount ?? 0) > ($1.followerCount ?? 0) }
        let result = Array(sorted.prefix(limit))
        print("🔧 [SUGGESTIONS] Returning \(result.count) filtered popular users for suggestions (excludes followed users)")
        return result
    }

    // MARK: - Smart People to Follow Algorithm
    func fetchPeopleToFollow(limit: Int = 10) async throws -> [RecommendedPerson] {
        let relationshipService = RelationshipService.shared
        let client = SupabaseService.shared.client
        
        // Get current user and their following count
        guard let currentUserId = try? await client.auth.user().id else { return [] }
        let followingUsers = try await relationshipService.fetchFollowing(for: currentUserId)
        let followingCount = followingUsers.count
        
        print("🎯 [PEOPLE TO FOLLOW] User follows \(followingCount) people - adapting algorithm")
        
        var recommendedPeople: [RecommendedPerson] = []
        
        switch followingCount {
        case 0...5:
            // New users: Bootstrap with popular tastemakers
            print("🎯 [PEOPLE TO FOLLOW] New user path - showing popular curators")
            let popularProfiles = try await fetchPopularUsers(limit: limit)
            recommendedPeople = popularProfiles.map { profile in
                RecommendedPerson(
                    profile: profile,
                    context: .popularCurator,
                    contextDetails: "\(profile.followerCount ?? 0) followers"
                )
            }
            
        case 6...15:
            // Growing network: Mix popular curators + friends-of-friends
            print("🎯 [PEOPLE TO FOLLOW] Growing user path - mixing popular + friends-of-friends")
            let popularLimit = max(1, limit / 3) // ~33% popular
            let friendsLimit = limit - popularLimit // ~67% friends-of-friends
            
            async let popularProfiles = fetchPopularUsers(limit: popularLimit * 2) // Fetch more to account for filtering
            async let suggestedProfiles = fetchSuggestedUsers(limit: friendsLimit)
            
            let (popular, suggested) = try await (popularProfiles, suggestedProfiles)
            
            // Add popular curators
            let popularRecommendations = popular.prefix(popularLimit).map { profile in
                RecommendedPerson(
                    profile: profile,
                    context: .popularCurator,
                    contextDetails: "\(profile.followerCount ?? 0) followers"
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
            print("🎯 [PEOPLE TO FOLLOW] Established user path - friends-of-friends + active users")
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
        print("🎯 [PEOPLE TO FOLLOW] Returning \(shuffled.count) recommendations")
        
        return Array(shuffled)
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
                    .from("user_favorites")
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
            print("[FriendsService] Error filtering blocked users: \(error)")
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
            print("[FriendsService] Error filtering users who blocked me: \(error)")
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
            print("[FriendsService] Error filtering pending follow requests: \(error)")
            // If filtering fails, return original profiles
            return profiles
        }
        
        return filteredProfiles
    }
} 