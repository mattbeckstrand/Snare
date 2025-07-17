import Foundation
import Supabase

@MainActor
class CommentLikeService: ObservableObject {
    static let shared = CommentLikeService()
    private let client: SupabaseClient
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }

    func likeComment(_ commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        // Create a simple dictionary for the database insert
        let likeData = [
            "user_id": userId.uuidString,
            "comment_id": commentId.uuidString
        ]
        
        do {
            let result = try await client.database
                .from("comment_likes")
                .insert(likeData)
                .execute()
            
            print("[DEBUG] Comment like inserted successfully: \(result)")
            
            // Create notification for comment like
            try await createCommentLikeNotification(commentId: commentId, userId: userId)
        } catch let error as PostgrestError {
            if error.code == "23505" {
                // Duplicate like, ignore
                print("[DEBUG] Duplicate comment like ignored")
                return
            } else {
                print("[DEBUG] Error inserting comment like: \(error)")
                throw error
            }
        }
    }

    func unlikeComment(_ commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        _ = try await client.database
            .from("comment_likes")
            .delete()
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .execute()
    }

    func hasLikedComment(_ commentId: UUID) async throws -> Bool {
        let userId = try await client.auth.session.user.id
        let response = try await client.database
            .from("comment_likes")
            .select("comment_id", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .limit(1)
            .execute()
        return (response.count ?? 0) > 0
    }

    func getLikeCount(for commentId: UUID) async throws -> Int {
        let response = try await client.database
            .from("comment_likes")
            .select("*", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .execute()
        return response.count ?? 0
    }
    
    // MARK: - Private Methods
    
    private func createCommentLikeNotification(commentId: UUID, userId: UUID) async throws {
        // Try to get comment from review_comments first
        do {
            let reviewComments: [ReviewComment] = try await client.database
                .from("review_comments")
                .select("*, author:profiles(*)")
                .eq("id", value: commentId.uuidString)
                .execute()
                .value
            
            if let comment = reviewComments.first {
                // This is a review comment
                guard comment.authorId != userId else { return } // Don't notify self-likes
                
                let likerProfile: Profile = try await client.database
                    .from("profiles")
                    .select("*")
                    .eq("id", value: userId.uuidString)
                    .single()
                    .execute()
                    .value
                
                let likerName = likerProfile.displayName ?? likerProfile.username ?? "Someone"
                let likerAvatarUrl = likerProfile.avatar_url
                
                print("[DEBUG] Creating review comment like notification - likerName: \(likerName), likerAvatarUrl: \(String(describing: likerAvatarUrl))")
                
                let data = NotificationData(
                    reviewId: comment.reviewId,
                    commentId: commentId,
                    likerId: userId,
                    likerName: likerName,
                    likerAvatarUrl: likerAvatarUrl,
                    reviewType: "review",
                    commentContent: comment.content
                )
                
                _ = try await NotificationService.shared.createNotification(
                    userId: comment.authorId,
                    type: .like,
                    title: "New Like",
                    message: "\(likerName) liked your comment.",
                    data: data
                )
                return
            }
        } catch {
            print("[DEBUG] Comment not found in review_comments: \(error)")
        }
        
        // Try to get comment from discovery_comments
        do {
            let discoveryComments: [DiscoveryComment] = try await client.database
                .from("discovery_comments")
                .select("*, author:profiles(*)")
                .eq("id", value: commentId.uuidString)
                .execute()
                .value
            
            if let comment = discoveryComments.first {
                // This is a discovery comment
                guard comment.authorId != userId else { return } // Don't notify self-likes
                
                let likerProfile: Profile = try await client.database
                    .from("profiles")
                    .select("*")
                    .eq("id", value: userId.uuidString)
                    .single()
                    .execute()
                    .value
                
                let likerName = likerProfile.displayName ?? likerProfile.username ?? "Someone"
                let likerAvatarUrl = likerProfile.avatar_url
                
                print("[DEBUG] Creating discovery comment like notification - likerName: \(likerName), likerAvatarUrl: \(String(describing: likerAvatarUrl))")
                
                let data = NotificationData(
                    reviewId: comment.discoveryId,
                    commentId: commentId,
                    likerId: userId,
                    likerName: likerName,
                    likerAvatarUrl: likerAvatarUrl,
                    reviewType: "discovery",
                    commentContent: comment.content
                )
                
                _ = try await NotificationService.shared.createNotification(
                    userId: comment.authorId,
                    type: .like,
                    title: "New Like",
                    message: "\(likerName) liked your comment.",
                    data: data
                )
                return
            }
        } catch {
            print("[DEBUG] Comment not found in discovery_comments: \(error)")
        }
        
        print("[DEBUG] Warning: Comment \(commentId) not found in any comment table")
    }
} 