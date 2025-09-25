import Foundation

struct ProfileSummary: Codable, Equatable {
    let userId: String
    let listens: Int
    let reviews: Int
    let replies: Int
    let playlists: Int
    let lastUpdatedAt: Date
}

@MainActor
final class ProfileSummaryService: ObservableObject {
    static let shared = ProfileSummaryService()

    private let cache = CacheService.shared

    private init() {}

    private func cacheKey(for userId: String) -> String { "profile_summary_\(userId)" }

    func loadCachedSummary(for userId: String, ttlSeconds: TimeInterval = 600) -> ProfileSummary? {
        // Prefer a shorter TTL for UI counts so we refresh more often than global default
        if let summary: ProfileSummary = cache.load(type: ProfileSummary.self, for: cacheKey(for: userId), ttl: ttlSeconds) {
            return summary
        }
        // Fallback to long-lived cache if present (maintains backwards compat)
        return cache.load(type: ProfileSummary.self, for: cacheKey(for: userId))
    }

    func refreshSummary(for userUUID: UUID) async -> ProfileSummary? {
        let uidString = userUUID.uuidString

        do {
            async let listensTask = SupabaseService.shared.getListeningHistoryCount(userId: userUUID)
            async let reviewsTask = SupabaseService.shared.getUserFavoriteCount(userId: userUUID)
            async let commentsTask = ReviewCommentService.shared.getAllUserCommentCount(userId: userUUID)
            async let repostsTask = RepostService.shared.getUserRepostCount(userId: userUUID)
            async let discoveriesTask = SupabaseService.shared.getUserDiscoveryCount(userId: userUUID)
            async let playlistsTask = UserPlaylistService.shared.fetchUserPlaylists(for: uidString)

            let (listens, reviews, comments, reposts, discoveries, playlists) = try await (
                listensTask, reviewsTask, commentsTask, repostsTask, discoveriesTask, playlistsTask
            )

            let replies = comments + reposts + reviews + discoveries
            let summary = ProfileSummary(
                userId: uidString,
                listens: max(0, listens),
                reviews: max(0, reviews),
                replies: max(0, replies),
                playlists: max(0, playlists.count),
                lastUpdatedAt: Date()
            )

            cache.save(object: summary, for: cacheKey(for: uidString))
            return summary
        } catch {
            return nil
        }
    }
}


