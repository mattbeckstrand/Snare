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
            
            print("[DEBUG] Comment like inserted successfully - notification will be handled by database trigger")
            
            // Send push notification
            await sendLikeNotification(for: commentId, from: userId.uuidString)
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
    
    // MARK: - Push Notification Helpers
    
    private func sendLikeNotification(for commentId: UUID, from likerId: String) async {
        do {
            // Get comment details to determine if it's a review or discovery comment
            let comment: [CommentLike] = try await client.database
                .from("comment_likes")
                .select("comment_id")
                .eq("comment_id", value: commentId.uuidString)
                .eq("user_id", value: likerId)
                .execute()
                .value
            
            guard let commentLike = comment.first else { return }
            
            // Check if this is a review comment or discovery comment
            let reviewComment: [ReviewComment] = try await client.database
                .from("review_comments")
                .select("*, author:profiles(*)")
                .eq("id", value: commentId.uuidString)
                .execute()
                .value
            
            if let reviewComment = reviewComment.first {
                // This is a review comment
                let authorId = reviewComment.authorId.uuidString
                let likerName = await getLikerName(userId: likerId)
                
                await SocialNotificationService.shared.sendLikeNotification(
                    to: authorId,
                    from: likerName,
                    contentType: "comment",
                    contentId: reviewComment.reviewId,
                    commentId: commentId.uuidString
                )
            } else {
                // Check if it's a discovery comment
                let discoveryComment: [DiscoveryComment] = try await client.database
                    .from("discovery_comments")
                    .select("*, author:profiles(*)")
                    .eq("id", value: commentId.uuidString)
                    .execute()
                    .value
                
                if let discoveryComment = discoveryComment.first {
                    // This is a discovery comment
                    let authorId = discoveryComment.authorId.uuidString
                    let likerName = await getLikerName(userId: likerId)
                    
                    await SocialNotificationService.shared.sendLikeNotification(
                        to: authorId,
                        from: likerName,
                        contentType: "comment",
                        contentId: discoveryComment.discoveryId,
                        commentId: commentId.uuidString
                    )
                }
            }
        } catch {
            print("❌ [CommentLikeService] Failed to send like notification: \(error)")
        }
    }
    
    private func getLikerName(userId: String) async -> String {
        do {
            let profile: [Profile] = try await client.database
                .from("profiles")
                .select("id, display_name, username")
                .eq("id", value: userId)
                .execute()
                .value
            
            if let profile = profile.first {
                return profile.displayName ?? profile.username ?? "Someone"
            }
        } catch {
            print("❌ [CommentLikeService] Failed to get liker name: \(error)")
        }
        return "Someone"
    }
} 