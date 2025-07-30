import Foundation

class FriendsService {
    static let shared = FriendsService()
    private init() {}

    // MARK: - Fetch Popular Users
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
        let currentUserIdString = currentUserId.uuidString

        // Filter out current user and sort by follower count
        var filtered = profiles.filter { $0.id != currentUserIdString }
        
        // Filter out blocked users
        filtered = await filterBlockedUsers(from: filtered, currentUserId: currentUserId)
        
        // Filter out users who have blocked the current user
        filtered = await filterUsersWhoBlockedMe(from: filtered, currentUserId: currentUserId)
        
        let sorted = filtered.sorted { ($0.followerCount ?? 0) > ($1.followerCount ?? 0) }
        return sorted
    }

    // MARK: - Fetch Contacts On Snare
    func fetchContactsOnSnare() async throws -> [Profile] {
        // TODO: Implement contacts matching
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
                    secondDegreeMap[p.id, default: 0] += 1
                }
            }
        }

        // Get all users the current user is following (to exclude them from suggestions)
        let followingIds = Set(firstDegree.map { $0.id })
        let currentUserIdString = currentUserId.uuidString
        var suggestions: [Profile] = []

        if !secondDegreeMap.isEmpty {
            // Fetch profile data for candidate ids sorted by count
            let sortedIds = secondDegreeMap.sorted { $0.value > $1.value }
                .compactMap { $0.key }
                .filter { $0 != currentUserIdString && !followingIds.contains($0) }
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
            let popularExtras: [Profile] = try await fetchPopularUsers(limit: limit * 2)
            for p in popularExtras where suggestions.count < limit {
                if p.id != currentUserIdString && !followingIds.contains(p.id) && !suggestions.contains(where: { $0.id == p.id }) {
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