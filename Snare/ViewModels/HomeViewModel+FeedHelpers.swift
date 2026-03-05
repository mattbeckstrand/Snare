import SwiftUI

// MARK: - Feed Retrieval Helpers
extension HomeViewModel {
    /// Fetch recent reposts from followed users (and self)
    func fetchRecentReposts(userIds: [String]) async -> [Repost] {
        do {
            let client = SupabaseService.shared.client
            let reposts: [Repost] = try await client.database
                .from("reposts")
                .select("id, user_id, content_type, content_id, created_at, user:profiles!user_id(*)")
                .in("user_id", values: userIds)
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value
            return await RepostService.shared.enrichForHomeFeed(reposts)
        } catch {
            print("[HomeViewModel] Error in fetchRecentReposts: \(error)")
            return []
        }
    }
}

fileprivate extension Array where Element == Song {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
} 
