import Foundation

// MARK: - User Activity & Block Filtering

extension SupabaseService {

    // MARK: - User Activity

    func fetchFollowingListeningActivity() async throws -> [ListeningHistory] {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        struct RPCParams: Encodable { let user_id: String }
        let params = RPCParams(user_id: user.id.uuidString)

        return try await client
            .rpc("get_following_listening_activity", params: params)
            .select()
            .execute()
            .value
    }

    func fetchRecentReviewsFromUsers(_ userIds: [UUID], currentUserId: UUID? = nil) async throws -> [UserFavorite] {
        guard !userIds.isEmpty else { return [] }

        let userIdStrings = userIds.map { $0.uuidString }

        var reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*, user:profiles!user_id(*)")
            .in("user_id", values: userIdStrings)
            .order("created_at", ascending: false)
            .limit(50)
            .execute()
            .value

        // Filter out discovery shares since they're handled separately
        reviews = reviews.filter { !$0.isDiscoveryShare }

        // Filter out reviews from blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            reviews = await filterBlockedUsers(from: reviews, currentUserId: currentUserId)
        }

        return reviews
    }

    // MARK: - Block Filtering

    /// Filter out reviews from users that the current user has blocked
    func filterBlockedUsers(from reviews: [UserFavorite], currentUserId: UUID) async -> [UserFavorite] {
        var filteredReviews = reviews

        // Get all users that the current user has blocked
        do {
            let blockedProfiles = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedProfiles.compactMap { UUID(uuidString: $0.id) })

            // Filter out reviews from blocked users
            filteredReviews = reviews.filter { review in
                guard let reviewUserId = UUID(uuidString: review.userId) else { return true }
                return !blockedUserIds.contains(reviewUserId)
            }
        } catch {
            // If filtering fails, return original reviews
            return reviews
        }

        return filteredReviews
    }

    /// Filter out profiles from users who have blocked the current user
    func filterUsersWhoBlockedMe(from profiles: [Profile]) async -> [Profile] {
        var filteredProfiles = profiles

        // Get current user ID
        guard let currentUser = authService.session?.user else { return profiles }

        do {
            let usersWhoBlockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentUser.id)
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

    // MARK: - Blocked Songs Filtering

    /// Filter out blocked songs from listening history
    /// - Parameters:
    ///   - history: The listening history to filter
    ///   - userId: The user ID to check blocked songs for
    /// - Returns: Filtered listening history without blocked songs
    func filterBlockedSongs(_ history: [ListeningHistory], for userId: UUID) async -> [ListeningHistory] {
        do {
            let blockedSongIds = try await SongBlockService.shared.getBlockedSongs(for: userId)
            return history.filter { !blockedSongIds.contains($0.songId) }
        } catch {
            // If we can't get blocked songs, return original history
            return history
        }
    }
}
