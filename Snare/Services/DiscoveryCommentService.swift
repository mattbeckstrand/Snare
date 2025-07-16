import Foundation
import Supabase

@MainActor
class DiscoveryCommentService: ObservableObject {
    static let shared = DiscoveryCommentService()
    private let client: SupabaseClient
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - CRUD
    func addComment(discoveryId: String, content: String, parentId: UUID? = nil) async throws -> DiscoveryComment {
        let userId = try await client.auth.session.user.id
        let insert = DiscoveryCommentInsert(
            discovery_id: discoveryId,
            author_id: userId.uuidString,
            content: content,
            parent_id: parentId?.uuidString
        )
        let response: [DiscoveryComment] = try await client.database
            .from("discovery_comments")
            .insert(insert)
            .select("*, author:profiles(*)")
            .execute()
            .value
        guard let new = response.first else {
            throw NSError(domain: "DiscoveryCommentService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to add comment"])
        }
        notifyCommentAdded()
        return new
    }
    
    func fetchComments(for discoveryId: String) async throws -> [DiscoveryComment] {
        try await client.database
            .from("discovery_comments")
            .select("*, author:profiles(*)")
            .eq("discovery_id", value: discoveryId)
            .order("created_at", ascending: true)
            .execute()
            .value
    }
    
    func deleteComment(commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        try await client.database
            .from("discovery_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString) // Ensure user can only delete their own comments
            .execute()
        notifyCommentDeleted()
    }
    
    // MARK: - Like functionality
    func likeComment(_ commentId: UUID) async throws {
        // For now, we'll implement a simple like system
        // In a real app, you'd want a separate likes table
        print("Like discovery comment: \(commentId)")
    }
    
    func unlikeComment(_ commentId: UUID) async throws {
        // For now, we'll implement a simple like system
        // In a real app, you'd want a separate likes table
        print("Unlike discovery comment: \(commentId)")
    }
    
    func hasLikedComment(_ commentId: UUID) async throws -> Bool? {
        // For now, return false as we don't have a likes table
        // In a real app, you'd check the likes table
        return false
    }
    
    func getLikeCount(for commentId: UUID) async throws -> Int? {
        // For now, return 0 as we don't have a likes table
        // In a real app, you'd count likes from the likes table
        return 0
    }
    
    func getCommentCount(for discoveryId: String) async throws -> Int {
        // Use head: true with count: .exact so Supabase returns the total number of rows in the
        // Content-Range header. Without `count: .exact` the `count` property will be nil and the UI
        // will always show 0 comments.
        let response = try await client.database
            .from("discovery_comments")
            .select("id", head: true, count: .exact)
            .eq("discovery_id", value: discoveryId)
            .execute()
        return response.count ?? 0
    }
    
    func getReplyCount(for commentId: UUID) async throws -> Int {
        let response = try await client.database
            .from("discovery_comments")
            .select("id", head: true, count: .exact)
            .eq("parent_id", value: commentId.uuidString)
            .execute()
        return response.count ?? 0
    }
    
    // MARK: - Notification helpers
    private func notifyCommentAdded() {
        NotificationCenter.default.post(name: NSNotification.Name("DiscoveryCommentAdded"), object: nil)
    }
    private func notifyCommentDeleted() {
        NotificationCenter.default.post(name: NSNotification.Name("DiscoveryCommentDeleted"), object: nil)
    }
} 