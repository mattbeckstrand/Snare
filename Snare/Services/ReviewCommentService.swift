import Foundation
import Supabase

@MainActor
class ReviewCommentService: ObservableObject {
    static let shared = ReviewCommentService()
    
    private let client: SupabaseClient
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - Review Comment Operations
    
    func addComment(reviewId: String, content: String, parentId: UUID? = nil) async throws -> ReviewComment {
        let userId = try await client.auth.session.user.id
        
        let commentInsert = ReviewCommentInsert(
            review_id: reviewId,
            author_id: userId.uuidString,
            content: content,
            parent_id: parentId?.uuidString // Pass parent_id for threading
        )
        
        let response: [ReviewComment] = try await client.database
            .from("review_comments")
            .insert(commentInsert)
            .select("*, author:profiles(*)")
            .execute()
            .value
        
        guard let newComment = response.first else {
            throw NSError(domain: "ReviewCommentService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to add comment"])
        }
        return newComment
    }
    
    func fetchComments(for reviewId: String) async throws -> [ReviewComment] {
        let response: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*, author:profiles(*)")
            .eq("review_id", value: reviewId)
            .order("created_at", ascending: true)
            .execute()
            .value
        return response
    }
    
    func updateComment(commentId: UUID, content: String) async throws {
        let userId = try await client.auth.session.user.id
        
        try await client.database
            .from("review_comments")
            .update(["content": content, "updated_at": Date().iso8601String])
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString) // Ensure user can only update their own comments
            .execute()
    }
    
    func deleteComment(commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        try await client.database
            .from("review_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString) // Ensure user can only delete their own comments
            .execute()
    }
    
    func getCommentCount(for reviewId: String) async throws -> Int {
        let response = try await client.database
            .from("review_comments")
            .select("id", head: true) // Only get the count, not the rows
            .eq("review_id", value: reviewId)
            .execute()
        return response.count ?? 0
    }
} 