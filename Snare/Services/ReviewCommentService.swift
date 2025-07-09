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
    
    // MARK: - Comment Like Operations
    
    struct CommentLikeInsert: Encodable {
        let comment_id: String
        let user_id: String
    }

    /// Check if the current user has liked a comment
    func hasLikedComment(_ commentId: UUID) async throws -> Bool {
        let userId = try await client.auth.session.user.id
        print("[DEBUG] hasLikedComment: userId=\(userId.uuidString), commentId=\(commentId.uuidString)")
        let response = try await client.database
            .from("comment_likes")
            .select("comment_id", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .limit(1)
            .execute()
        print("[DEBUG] hasLikedComment response: \(response)")
        // Print all likes for this user/comment for debugging
        Task {
            do {
                let allLikes = try await client.database
                    .from("comment_likes")
                    .select("*")
                    .eq("comment_id", value: commentId.uuidString)
                    .eq("user_id", value: userId.uuidString)
                    .execute()
                print("[DEBUG] All likes for comment/user: \(allLikes)")
            } catch {
                print("[DEBUG] Error fetching all likes: \(error)")
            }
        }
        return (response.count ?? 0) > 0
    }

    /// Get like count for a comment
    func getLikeCount(for commentId: UUID) async throws -> Int {
        let response = try await client.database
            .from("comment_likes")
            .select("*", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .execute()
        print("[DEBUG] getLikeCount response: \(response), count: \(response.count ?? -1)")
        return response.count ?? 0
    }

    /// Like a comment
    func likeComment(_ commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        print("[DEBUG] likeComment: userId=\(userId.uuidString), commentId=\(commentId.uuidString)")
        let insertData = CommentLikeInsert(
            comment_id: commentId.uuidString,
            user_id: userId.uuidString
        )
        do {
            let result = try await client.database
                .from("comment_likes")
                .insert(insertData)
                .execute()
            print("[DEBUG] likeComment insert result: \(result)")
        } catch let error as PostgrestError {
            if error.code == "23505" {
                print("[DEBUG] likeComment duplicate like ignored")
                return
            } else {
                print("[DEBUG] likeComment error: \(error)")
                throw error
            }
        }
    }

    /// Unlike a comment
    func unlikeComment(_ commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        _ = try await client.database
            .from("comment_likes")
            .delete()
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .execute()
    }
} 