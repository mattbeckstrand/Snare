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
        
        // Notification Logic
        let profiles: [Profile] = try await client.database.from("profiles").select("*").eq("id", value: userId.uuidString).execute().value
        let commenterProfile = profiles.first
        let commenterName = commenterProfile?.displayName ?? commenterProfile?.username ?? "Someone"
        let commenterAvatarUrl = commenterProfile?.avatar_url
        
        print("[DEBUG] Creating comment notification - commenterName: \(commenterName), commenterAvatarUrl: \(String(describing: commenterAvatarUrl))")
        
        if let parentId = parentId {
            let parentComments: [DiscoveryComment] = try await client.database.from("discovery_comments").select("*").eq("id", value: parentId.uuidString).execute().value
            if let parentComment = parentComments.first, parentComment.authorId != userId {
                let data = NotificationData(commentId: new.id, commenterId: userId, commenterName: commenterName, commenterAvatarUrl: commenterAvatarUrl, commentContent: content)
                _ = try await NotificationService.shared.createNotification(userId: parentComment.authorId, type: .comment, title: "New Reply", message: "\(commenterName) replied to you.", data: data)
            }
        } else {
            let discoveries: [Discovery] = try await client.database.from("discoveries").select("*").eq("id", value: discoveryId).execute().value
            if let discovery = discoveries.first, let discoveryOwnerId = UUID(uuidString: discovery.userId), discoveryOwnerId != userId {
                let data = NotificationData(reviewId: discoveryId, commentId: new.id, commenterId: userId, commenterName: commenterName, commenterAvatarUrl: commenterAvatarUrl, reviewTitle: discovery.title, reviewType: discovery.itemType, commentContent: content)
                _ = try await NotificationService.shared.createNotification(userId: discoveryOwnerId, type: .comment, title: "New Comment", message: "\(commenterName) commented on your discovery.", data: data)
            }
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
            
            print("[DEBUG] Discovery comment like inserted successfully: \(result)")
        } catch let error as PostgrestError {
            if error.code == "23505" {
                // Duplicate like, ignore
                print("[DEBUG] Duplicate discovery comment like ignored")
                return
            } else {
                print("[DEBUG] Error inserting discovery comment like: \(error)")
                throw error
            }
        }
        
        let comment: DiscoveryComment = try await client.database
            .from("discovery_comments")
            .select("*, author:profiles(*)")
            .eq("id", value: commentId)
            .single()
            .execute()
            .value
        
        guard comment.authorId != userId else { return }

        let likerProfile: Profile = try await client.database
            .from("profiles")
            .select("*")
            .eq("id", value: userId)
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
    }
    
    func unlikeComment(_ commentId: UUID) async throws {
         let userId = try await client.auth.session.user.id
        try await client.database
            .from("comment_likes")
            .delete()
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .execute()
    }
    
    func hasLikedComment(_ commentId: UUID) async throws -> Bool? {
        let userId = try await client.auth.session.user.id
        let response: [CommentLike] = try await client.database
            .from("comment_likes")
            .select()
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .execute()
            .value
        return !response.isEmpty
    }
    
    func getLikeCount(for commentId: UUID) async throws -> Int? {
        let response: [CommentLike] = try await client.database
            .from("comment_likes")
            .select()
            .eq("comment_id", value: commentId.uuidString)
            .execute()
            .value
        return response.count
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