import Foundation
import Supabase

/// Shared protocol for comment services (ReviewCommentService and DiscoveryCommentService).
/// Extracts common caching, count queries, notification posting, and content validation.
@MainActor
protocol CommentServiceProtocol: AnyObject {
    associatedtype CommentType: Codable & Identifiable

    /// Database table name (e.g. "review_comments" or "discovery_comments")
    var tableName: String { get }
    /// Column that links a comment to its parent content (e.g. "review_id" or "discovery_id")
    var parentIdColumn: String { get }

    // Notification names
    var addedNotificationName: String { get }
    var deletedNotificationName: String { get }
    var updatedNotificationName: String { get }

    /// Supabase client for database queries
    var client: SupabaseClient { get }

    /// In-memory comment cache keyed by parent content ID
    var commentCache: [String: [CommentType]] { get set }

    /// Concrete fetch implementation (includes mention enrichment, etc.)
    func fetchComments(for parentId: String) async throws -> [CommentType]
}

// MARK: - Default Implementations
@MainActor
extension CommentServiceProtocol {

    // MARK: Cache Management

    @discardableResult
    func prefetchComments(for parentId: String) async throws -> [CommentType] {
        if let cached = commentCache[parentId] { return cached }
        let fetched = try await fetchComments(for: parentId)
        commentCache[parentId] = fetched
        return fetched
    }

    func cachedComments(for parentId: String) -> [CommentType]? {
        commentCache[parentId]
    }

    func clearCache(for parentId: String) {
        commentCache.removeValue(forKey: parentId)
    }

    func clearAllCache() {
        commentCache.removeAll()
    }

    // MARK: Count Queries

    func getCommentCount(for parentId: String) async throws -> Int {
        let response = try await client.database
            .from(tableName)
            .select("id", head: true, count: .exact)
            .eq(parentIdColumn, value: parentId)
            .execute()
        return response.count ?? 0
    }

    func getReplyCount(for commentId: UUID) async throws -> Int {
        let response = try await client.database
            .from(tableName)
            .select("id", head: true, count: .exact)
            .eq("parent_id", value: commentId.uuidString)
            .execute()
        return response.count ?? 0
    }

    // MARK: Notification Posting

    func notifyCommentAdded() {
        NotificationCenter.default.post(name: NSNotification.Name(addedNotificationName), object: nil)
    }

    func notifyCommentDeleted() {
        NotificationCenter.default.post(name: NSNotification.Name(deletedNotificationName), object: nil)
    }

    func notifyCommentUpdated() {
        NotificationCenter.default.post(name: NSNotification.Name(updatedNotificationName), object: nil)
    }

    // MARK: Content Validation

    func validateAndFilterContent(_ content: String) throws -> String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "CommentService", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "Comment cannot be empty"])
        }
        let filterResult = ContentFilterService.shared.filterContent(trimmed)
        if !filterResult.isAppropriate {
            throw NSError(domain: "CommentService", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: filterResult.errorMessage ?? "Your comment contains inappropriate content. Please revise and try again."])
        }
        return trimmed
    }

    func extractAndValidateMentions(from content: String) async throws -> [Profile] {
        let usernames = MentionService.shared.extractMentions(from: content)
        return try await MentionService.shared.validateMentions(usernames)
    }
}
