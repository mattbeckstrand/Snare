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
            
            // Send notification for comment like
            await sendCommentLikeNotification(commentId: commentId, from: userId.uuidString)
        } catch {
            // Check for duplicate error (code 23505)
            if error.localizedDescription.contains("23505") || error.localizedDescription.contains("duplicate") {
                return
            }
            
            throw error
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
    
    // MARK: - Comment Like Notifications
    
    func sendCommentLikeNotification(commentId: UUID, from likerId: String) async {
        do {
            // First, try to find the comment in review_comments
            let reviewComment: [ReviewComment] = try await client.database
                .from("review_comments")
                .select("*, author:profiles(*), review:reviews(*)")
                .eq("id", value: commentId.uuidString)
                .execute()
                .value
            
            if let comment = reviewComment.first,
               let author = comment.author {
                
                // Don't send notification if liking own comment
                if author.id == likerId {
                    return
                }
                
                // Get review details
                let review: [UserFavorite] = try await client.database
                    .from("reviews")
                    .select()
                    .eq("id", value: comment.reviewId)
                    .execute()
                    .value
                
                guard let reviewData = review.first else {
                    return
                }
                
                // Get liker profile
                let likerProfile: [Profile] = try await client.database
                    .from("profiles")
                    .select()
                    .eq("id", value: likerId)
                    .execute()
                    .value
                
                guard let liker = likerProfile.first else {
                    return
                }
                
                let likerName = liker.displayName ?? liker.username ?? "Someone"
                
                // Send notification for review comment like
                await SocialNotificationService.shared.sendLikeNotification(
                    to: author.id,
                    from: likerName,
                    likerId: likerId,
                    contentType: "comment",
                    contentId: commentId.uuidString, // Use comment ID for navigation
                    commentId: commentId.uuidString,
                    contentTitle: reviewData.title,
                    contentArtist: reviewData.artist,
                    parentType: "review",
                    parentId: comment.reviewId
                )
                return
            }
            
            // If not found in review_comments, try discovery_comments
            let discoveryComment: [DiscoveryComment] = try await client.database
                .from("discovery_comments")
                .select("*, author:profiles(*), discovery:discoveries(*)")
                .eq("id", value: commentId.uuidString)
                .execute()
                .value
            
            if let comment = discoveryComment.first,
               let author = comment.author {
                
                // Don't send notification if liking own comment
                if author.id == likerId {
                    return
                }
                
                // Get discovery details
                let discovery: [Discovery] = try await client.database
                    .from("discoveries")
                    .select()
                    .eq("id", value: comment.discoveryId)
                    .execute()
                    .value
                
                guard let discoveryData = discovery.first else {
                    return
                }
                
                // Get liker profile
                let likerProfile: [Profile] = try await client.database
                    .from("profiles")
                    .select()
                    .eq("id", value: likerId)
                    .execute()
                    .value
                
                guard let liker = likerProfile.first else {
                    return
                }
                
                let likerName = liker.displayName ?? liker.username ?? "Someone"
                
                // Send notification for discovery comment like
                await SocialNotificationService.shared.sendLikeNotification(
                    to: author.id,
                    from: likerName,
                    likerId: likerId,
                    contentType: "comment",
                    contentId: commentId.uuidString, // Use comment ID for navigation
                    commentId: commentId.uuidString,
                    contentTitle: discoveryData.title,
                    contentArtist: discoveryData.artist,
                    parentType: "discovery",
                    parentId: comment.discoveryId
                )
            }
            
        } catch {
            // Silently fail - notification is not critical
        }
    }
    
    // MARK: - Notification Helpers (Deprecated - Now handled by database triggers)
    
    // These functions are no longer needed as notifications are handled by database triggers
    // Keeping for reference but they should not be called
} 