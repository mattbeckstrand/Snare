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
        // Notification logic
        // Fetch the current user's profile for display name/username
        let profiles: [Profile] = try await client.database
            .from("profiles")
            .select("*")
            .eq("id", value: userId.uuidString)
            .execute().value
        let currentProfile = profiles.first
        let commenterName = currentProfile?.displayName ?? currentProfile?.username ?? "Someone"
        let commenterAvatarUrl = currentProfile?.avatar_url
        if let parentId = parentId {
            // This is a reply to a comment
            let parentComments: [ReviewComment] = try await client.database
                .from("review_comments")
                .select("*")
                .eq("id", value: parentId.uuidString)
                .execute().value
            if let parentComment = parentComments.first, parentComment.authorId != userId {
                let data = NotificationData(
                    reviewId: nil,
                    commentId: newComment.id, // FIX: use reply's ID, not parent
                    likerId: nil,
                    likerName: nil,
                    commenterId: userId,
                    commenterName: commenterName,
                    commenterAvatarUrl: commenterAvatarUrl,
                    reviewTitle: nil,
                    reviewType: nil,
                    commentContent: content, // reply's content
                    followerId: nil,
                    followerName: nil
                )
                let notificationId = try await NotificationService.shared.createNotification(
                    userId: parentComment.authorId,
                    type: .comment,
                    title: "New Reply",
                    message: "\(data.commenterName ?? "Someone") replied to your comment.",
                    data: data
                )
                print("[DEBUG] New Reply notification ID: \(notificationId)")
            }
        } else {
            // This is a top-level comment on a review
            let reviews: [UserFavorite] = try await client.database
                .from("reviews")
                .select("*")
                .eq("id", value: reviewId)
                .execute().value
            if let review = reviews.first, let reviewOwnerId = UUID(uuidString: review.userId), reviewOwnerId != userId {
                let data = NotificationData(
                    reviewId: reviewId,
                    commentId: newComment.id,
                    likerId: nil,
                    likerName: nil,
                    commenterId: userId,
                    commenterName: commenterName,
                    commenterAvatarUrl: commenterAvatarUrl,
                    reviewTitle: review.title,
                    reviewType: review.itemType,
                    commentContent: content,
                    followerId: nil,
                    followerName: nil
                )
                let notificationId = try await NotificationService.shared.createNotification(
                    userId: reviewOwnerId,
                    type: .comment,
                    title: "New Comment",
                    message: "\(data.commenterName ?? "Someone") commented on your review.",
                    data: data
                )
                print("[DEBUG] New Comment notification ID: \(notificationId)")
            }
        }
        
        // Notify UI to update comment count
        notifyCommentAdded()
        
        return newComment
    }
    
    // MARK: - Notification for UI Updates
    
    private func notifyCommentAdded() {
        NotificationCenter.default.post(name: NSNotification.Name("CommentAdded"), object: nil)
    }
    
    private func notifyCommentDeleted() {
        NotificationCenter.default.post(name: NSNotification.Name("CommentDeleted"), object: nil)
    }
    
    private func notifyCommentUpdated() {
        NotificationCenter.default.post(name: NSNotification.Name("CommentUpdated"), object: nil)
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
    
    func getUserCommentCount(userId: UUID) async throws -> Int {
        print("[DEBUG] Getting comment count for user: \(userId)")
        print("[DEBUG] User ID as string: \(userId.uuidString)")
        
        // Count review comments for this specific user using count query
        let reviewCommentResponse = try await client.database
            .from("review_comments")
            .select("id", head: true, count: .exact)
            .eq("author_id", value: userId.uuidString)
            .execute()
        
        let reviewCommentCount = reviewCommentResponse.count ?? 0
        print("[DEBUG] Found \(reviewCommentCount) review comments for user \(userId.uuidString)")
        
        // Count profile comments (if the table exists and is used)
        var profileCommentCount = 0
        do {
            let profileCommentResponse = try await client.database
                .from("profile_comments")
                .select("id", head: true, count: .exact)
                .eq("author_id", value: userId.uuidString)
                .execute()
            profileCommentCount = profileCommentResponse.count ?? 0
            print("[DEBUG] Found \(profileCommentCount) profile comments")
        } catch {
            // Profile comments table might not exist or be used, so we ignore this error
            print("[DEBUG] Profile comments table not available or not used: \(error)")
        }
        
        let totalCount = reviewCommentCount + profileCommentCount
        print("[DEBUG] Total comment count: \(totalCount)")
        return totalCount
    }
    
    func getUserComments(userId: UUID, limit: Int = 50, offset: Int = 0) async throws -> [ReviewComment] {
        let response: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*, author:profiles(*), review:reviews(*)")
            .eq("author_id", value: userId.uuidString)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        return response
    }
    
    // MARK: - Unified Comment Fetching
    
    /// Fetch both review comments and discovery comments for a user, returning them as a unified array
    func getAllUserComments(userId: UUID, limit: Int = 50, offset: Int = 0) async throws -> [Codable] {
        // Fetch review comments
        let reviewComments: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*, author:profiles(*), review:reviews(*)")
            .eq("author_id", value: userId.uuidString)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        
        // Fetch discovery comments
        let discoveryComments: [DiscoveryComment] = try await client.database
            .from("discovery_comments")
            .select("*, author:profiles(*)")
            .eq("author_id", value: userId.uuidString)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        
        // Combine and sort by creation date
        var allComments: [Codable] = []
        allComments.append(contentsOf: reviewComments)
        allComments.append(contentsOf: discoveryComments)
        
        // Sort by creation date (newest first)
        allComments.sort { (comment1, comment2) in
            let date1: Date
            let date2: Date
            
            if let reviewComment = comment1 as? ReviewComment {
                date1 = reviewComment.createdAt
            } else if let discoveryComment = comment1 as? DiscoveryComment {
                date1 = discoveryComment.createdAt
            } else {
                date1 = Date.distantPast
            }
            
            if let reviewComment = comment2 as? ReviewComment {
                date2 = reviewComment.createdAt
            } else if let discoveryComment = comment2 as? DiscoveryComment {
                date2 = discoveryComment.createdAt
            } else {
                date2 = Date.distantPast
            }
            
            return date1 > date2
        }
        
        // Apply limit to the combined results
        return Array(allComments.prefix(limit))
    }
    
    /// Get total count of all comments (both review and discovery) for a user
    func getAllUserCommentCount(userId: UUID) async throws -> Int {
        // Count review comments
        let reviewCommentResponse = try await client.database
            .from("review_comments")
            .select("id", head: true, count: .exact)
            .eq("author_id", value: userId.uuidString)
            .execute()
        
        let reviewCommentCount = reviewCommentResponse.count ?? 0
        
        // Count discovery comments
        let discoveryCommentResponse = try await client.database
            .from("discovery_comments")
            .select("id", head: true, count: .exact)
            .eq("author_id", value: userId.uuidString)
            .execute()
        
        let discoveryCommentCount = discoveryCommentResponse.count ?? 0
        
        return reviewCommentCount + discoveryCommentCount
    }

    func updateComment(commentId: UUID, content: String) async throws {
        let userId = try await client.auth.session.user.id
        
        try await client.database
            .from("review_comments")
            .update(["content": content, "updated_at": Date().iso8601String])
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString) // Ensure user can only update their own comments
            .execute()
        
        // Notify UI to update comment count (in case the update affects the count)
        notifyCommentUpdated()
    }
    
    func deleteComment(commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        try await client.database
            .from("review_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString) // Ensure user can only delete their own comments
            .execute()
        
        // Notify UI to update comment count
        notifyCommentDeleted()
    }
    
    func getCommentCount(for reviewId: String) async throws -> Int {
        // Use head: true with count: .exact so Supabase returns the total number of rows in the
        // Content-Range header. Without `count: .exact` the `count` property will be nil and the UI
        // will always show 0 comments.
        let response = try await client.database
            .from("review_comments")
            .select("id", head: true, count: .exact)
            .eq("review_id", value: reviewId)
            .execute()
        return response.count ?? 0
    }
    
    func getReplyCount(for commentId: UUID) async throws -> Int {
        let response = try await client.database
            .from("review_comments")
            .select("id", head: true, count: .exact)
            .eq("parent_id", value: commentId.uuidString)
            .execute()
        return response.count ?? 0
    }
    
    // MARK: - Comment Like Operations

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
        
        // Upsert the like
        let like = CommentLike(user_id: userId, comment_id: commentId)
        
        do {
            let result = try await client.database
                .from("comment_likes")
                .insert(like)
                .execute()
            print("[DEBUG] likeComment insert result: \(result)")
            // Fetch the comment to get the owner
            let comments: [ReviewComment] = try await client.database
                .from("review_comments")
                .select("*, author:profiles(*)")
                .eq("id", value: commentId.uuidString)
                .single()
                .execute()
                .value

            // Do not send a notification if the user is liking their own comment
            guard let comment = comments.first else { return }
            guard comment.authorId != userId else { return }

            // Prepare notification data
            let likerProfile: Profile = try await client.database
                .from("profiles")
                .select("*")
                .eq("id", value: userId.uuidString)
                .single()
                .execute()
                .value
            let likerName = likerProfile.displayName ?? likerProfile.username ?? "Someone"
            let likerAvatarUrl = likerProfile.avatar_url
            
            print("[DEBUG] Creating like notification - likerName: \(likerName), likerAvatarUrl: \(String(describing: likerAvatarUrl))")
            
            let data = NotificationData(
                reviewId: comment.reviewId,
                commentId: commentId,
                likerId: userId,
                likerName: likerName,
                likerAvatarUrl: likerAvatarUrl,
                commenterId: nil,
                commenterName: nil,
                reviewTitle: nil, // Can be fetched if needed, but keeping it simple for now
                reviewType: "song", // Assuming review comments are on songs for now
                commentContent: comment.content,
                followerId: nil,
                followerName: nil
            )
            // Create and send notification
            let notificationId = try await NotificationService.shared.createNotification(
                userId: comment.authorId,
                type: .like,
                title: "New Like",
                message: "\(data.likerName ?? "Someone") liked your comment.",
                data: data
            )
            print("[DEBUG] New Like notification ID: \(notificationId)")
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