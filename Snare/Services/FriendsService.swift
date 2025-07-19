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
        let filtered = profiles.filter { $0.id != currentUserIdString }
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

        // Exclude already-following and self
        let firstDegreeIds = Set(firstDegree.map { $0.id })
        let currentUserIdString = currentUserId.uuidString
        var suggestions: [Profile] = []

        if !secondDegreeMap.isEmpty {
            // Fetch profile data for candidate ids sorted by count
            let sortedIds = secondDegreeMap.sorted { $0.value > $1.value }
                .compactMap { $0.key }
                .filter { $0 != currentUserIdString && !firstDegreeIds.contains($0) }
                .prefix(limit)

            if !sortedIds.isEmpty {
                suggestions = try await client.database
                    .from("profiles")
                    .select()
                    .in("id", values: Array(sortedIds))
                    .execute()
                    .value
                
                // Double-check to filter out self from final results
                suggestions = suggestions.filter { $0.id != currentUserIdString }
            }
        }

        // Fallback: if fewer than limit suggestions, fetch additional popular users not followed yet
        if suggestions.count < limit {
            let popularExtras: [Profile] = try await fetchPopularUsers(limit: limit * 2)
            for p in popularExtras where suggestions.count < limit {
                if p.id != currentUserIdString && !firstDegreeIds.contains(p.id) && !suggestions.contains(where: { $0.id == p.id }) {
                    suggestions.append(p)
                }
            }
        }

        return suggestions
    }
} 