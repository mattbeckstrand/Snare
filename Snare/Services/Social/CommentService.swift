import Foundation
import Supabase

@MainActor
class ReviewCommentService: ObservableObject {
    static let shared = ReviewCommentService()
    private let client: SupabaseClient
    private let authService = AuthService.shared
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }

    // MARK: - Lightweight in-memory cache  (Tip #1)
    private var commentCache: [String: [ReviewComment]] = [:]

    /// Prefetch comments for a review and keep them in memory so they are ready when the user opens the detail view.
    @discardableResult
    func prefetchComments(for reviewId: String) async throws -> [ReviewComment] {
        // If cached already, return immediately to avoid duplicate network work
        if let cached = commentCache[reviewId] { return cached }
        let fetched = try await fetchComments(for: reviewId)
        commentCache[reviewId] = fetched
        return fetched
    }

    /// Return cached comments if they exist (nil otherwise)
    func cachedComments(for reviewId: String) -> [ReviewComment]? {
        commentCache[reviewId]
    }
    
    /// Clear cache for a specific review (useful for ensuring fresh data)
    func clearCache(for reviewId: String) {
        commentCache.removeValue(forKey: reviewId)
    }
    
    /// Clear all cache
    func clearAllCache() {
        commentCache.removeAll()
    }
    
    // MARK: - Comment Operations
    
    /// Add a comment to a review
    func addComment(reviewId: String, content: String, parentId: UUID? = nil) async throws -> ReviewComment {
        let user = try await client.auth.session.user
        
        // Content filtering
        let filterResult = ContentFilterService.shared.filterContent(content)
        if !filterResult.isAppropriate {
            throw NSError(domain: "CommentService", code: 400, userInfo: [NSLocalizedDescriptionKey: filterResult.errorMessage ?? "Content contains inappropriate material"])
        }
        
        // Extract and validate mentions
        let mentionedUsernames = MentionService.shared.extractMentions(from: content)
        let validatedUsers = try await MentionService.shared.validateMentions(mentionedUsernames)
        
        let comment = ReviewCommentInsert(
            review_id: reviewId,
            author_id: user.id.uuidString,
            content: content,
            parent_id: parentId?.uuidString
        )
        
        do {
            let result: [ReviewComment] = try await client.database
                .from("review_comments")
                .insert(comment)
                .select("*, author:profiles(*)")
                .execute()
                .value
            
            guard let newComment = result.first else {
                throw NSError(domain: "CommentService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to create comment"])
            }
            
            // Save mentions if any were found
            if !validatedUsers.isEmpty {
                do {
                    try await MentionService.shared.saveMentions(
                        mentionedUsers: validatedUsers,
                        mentioningUserId: user.id,
                        contentType: .reviewComment,
                        contentId: newComment.id
                    )
                    
                    await sendMentionNotifications(
                        to: validatedUsers,
                        from: user.id,
                        comment: newComment,
                        contentType: "review",
                        contentId: reviewId
                    )
                } catch {
                }
            }
            
            // Send notification based on whether this is a reply or a new comment
            if let parentId = parentId {
                // This is a reply to a comment
                await sendCommentReplyNotification(
                    reviewId: reviewId,
                    from: user.id.uuidString, // user.id is UUID, keep .uuidString
                    parentCommentId: parentId.uuidString, // parentId is UUID, keep .uuidString
                    replyCommentId: newComment.id.uuidString, // newComment.id is UUID, keep .uuidString
                    replyContent: content
                )
            } else {
                // This is a new comment on the review
                await sendCommentNotification(reviewId: reviewId, from: user.id.uuidString, commentId: newComment.id.uuidString, commentContent: content)
            }
            
            return newComment
        } catch {
            throw error
        }
    }
    
    // MARK: - Swift-based Notification Helpers
    
    private func sendCommentNotification(reviewId: String, from commenterId: String, commentId: String, commentContent: String) async {
        do {
            // Get review details
            let review: [UserFavorite] = try await client.database
                .from("reviews")
                .select()
                .eq("id", value: reviewId)
                .execute()
                .value
            
            guard let reviewData = review.first else {
                return
            }
            
            // Don't send notification if commenting on own review
            if reviewData.userId == commenterId {
                return
            }
            
            // Get commenter profile
            let commenterProfile: [Profile] = try await client.database
                .from("profiles")
                .select()
                .eq("id", value: commenterId)
                .execute()
                .value
            
            guard let commenter = commenterProfile.first else {
                return
            }
            
            let commenterName = commenter.displayName ?? commenter.username ?? "Someone"
            
            // Send notification
            await SocialNotificationService.shared.sendCommentNotification(
                to: reviewData.userId,
                from: commenterName,
                contentType: "review",
                contentId: reviewId,
                commentId: commentId, // Pass the actual comment ID
                commentContent: commentContent,
                contentTitle: reviewData.title,
                contentArtist: reviewData.artist
            )
            
        } catch {
        }
    }
    
    private func sendCommentReplyNotification(reviewId: String, from replierId: String, parentCommentId: String, replyCommentId: String, replyContent: String) async {
        do {
            // Get the parent comment to find its author
            let parentComment: [ReviewComment] = try await client.database
                .from("review_comments")
                .select("*, author:profiles(*)")
                .eq("id", value: parentCommentId)
                .execute()
                .value
            
            guard let parentCommentData = parentComment.first,
                  let parentAuthor = parentCommentData.author else {
                return
            }
            
            // Don't send notification if replying to own comment
            if parentAuthor.id == replierId { // parentAuthor.id is String, replierId is String
                return
            }
            
            // Get replier profile
            let replierProfile: [Profile] = try await client.database
                .from("profiles")
                .select()
                .eq("id", value: replierId)
                .execute()
                .value
            
            guard let replier = replierProfile.first else {
                return
            }
            
            let replierName = replier.displayName ?? replier.username ?? "Someone"
            
            // Get review details for context
            let review: [UserFavorite] = try await client.database
                .from("reviews")
                .select()
                .eq("id", value: reviewId)
                .execute()
                .value
            
            guard let reviewData = review.first else {
                return
            }
            
            // Send reply notification
            await SocialNotificationService.shared.sendCommentReplyNotification(
                to: parentAuthor.id,
                from: replierName,
                replierId: replierId,
                contentType: "review",
                contentId: reviewId,
                parentCommentId: parentCommentId,
                replyCommentId: replyCommentId,
                replyContent: replyContent,
                contentTitle: reviewData.title,
                contentArtist: reviewData.artist
            )
            
        } catch {
        }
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
    
    /// Fetch all comments for a given review
    func fetchComments(for reviewId: String) async throws -> [ReviewComment] {
        // First, fetch the comments with authors
        let comments: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*, author:profiles(*)")
            .eq("review_id", value: reviewId)
            .order("created_at", ascending: true)
            .execute()
            .value
        
        // For each comment, fetch its mentioned users separately
        var commentsWithMentions: [ReviewComment] = []
        
        for comment in comments {
            var mutableComment = comment
            
            do {
                // Fetch mentions for this specific comment
                let mentions: [Mention] = try await client.database
                    .from("mentions")
                    .select("*, mentioned_user:profiles!mentioned_user_id(*)")
                    .eq("content_id", value: comment.id.uuidString)
                    .eq("content_type", value: "review_comment")
                    .execute()
                    .value
                
                // Extract the mentioned users from the mentions
                let mentionedUsers = mentions.compactMap { mention in
                    mention.mentionedUser
                }
                
                mutableComment.mentionedUsers = mentionedUsers.isEmpty ? nil : mentionedUsers
                
            } catch {
                mutableComment.mentionedUsers = nil
            }
            
            commentsWithMentions.append(mutableComment)
        }
        
        return commentsWithMentions
    }
    
    func getUserCommentCount(userId: UUID) async throws -> Int {
        // Count review comments for this specific user using count query
        let reviewCommentResponse = try await client.database
            .from("review_comments")
            .select("id", head: true, count: .exact)
            .eq("author_id", value: userId.uuidString)
            .execute()
        
        let reviewCommentCount = reviewCommentResponse.count ?? 0
        
        // Count profile comments (if the table exists and is used)
        var profileCommentCount = 0
        do {
            let profileCommentResponse = try await client.database
                .from("profile_comments")
                .select("id", head: true, count: .exact)
                .eq("author_id", value: userId.uuidString)
                .execute()
            profileCommentCount = profileCommentResponse.count ?? 0
        } catch {
            // Profile comments table might not exist or be used, so we ignore this error
        }
        
        return reviewCommentCount + profileCommentCount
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

    func updateComment(commentId: UUID, content: String) async throws -> ReviewComment {
        let user = try await client.auth.session.user

        // Content filtering
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            throw NSError(domain: "CommentService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Content cannot be empty"])
        }
        let filterResult = ContentFilterService.shared.filterContent(trimmed)
        if !filterResult.isAppropriate {
            throw NSError(domain: "CommentService", code: 400, userInfo: [NSLocalizedDescriptionKey: filterResult.errorMessage ?? "Content contains inappropriate material"])
        }

        // Extract and validate mentions
        let mentionedUsernames = MentionService.shared.extractMentions(from: trimmed)
        let validatedUsers = try await MentionService.shared.validateMentions(mentionedUsernames)

        // Update comment content and edited_at; return full row with author
        let updatedRows: [ReviewComment] = try await client.database
            .from("review_comments")
            .update(["content": trimmed, "edited_at": Date().iso8601String])
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: user.id.uuidString)
            .select("*, author:profiles(*)")
            .execute()
            .value

        guard let updated = updatedRows.first else {
            throw NSError(domain: "CommentService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to update comment"])
        }

        // Reconcile mentions (no notifications on edit)
        do {
            try await MentionService.shared.deleteMentions(for: .reviewComment, contentId: commentId)
            if !validatedUsers.isEmpty {
                try await MentionService.shared.saveMentions(
                    mentionedUsers: validatedUsers,
                    mentioningUserId: user.id,
                    contentType: .reviewComment,
                    contentId: commentId
                )
            }
        } catch {
        }

        // Update cache entry if present
        if var cached = commentCache[updated.reviewId], let idx = cached.firstIndex(where: { $0.id == updated.id }) {
            cached[idx] = updated
            commentCache[updated.reviewId] = cached
        }

        notifyCommentUpdated()
        return updated
    }
    
    func deleteComment(commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        // Get the comment details before deletion to update cache
        let commentToDelete: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*, author:profiles(*)")
            .eq("id", value: commentId.uuidString)
            .execute()
            .value
        
        guard let comment = commentToDelete.first else {
            throw NSError(domain: "CommentService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Comment not found"])
        }
        
        // Use case-insensitive comparison for the database query
        try await client.database
            .from("review_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString.lowercased()) // Use lowercase for consistency
            .execute()
        
        // Update cache by removing the deleted comment
        if var cachedComments = commentCache[comment.reviewId] {
            cachedComments.removeAll { $0.id == commentId }
            commentCache[comment.reviewId] = cachedComments
        }
        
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
        let response = try await client.database
            .from("comment_likes")
            .select("comment_id", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .limit(1)
            .execute()
        return (response.count ?? 0) > 0
    }

    /// Get like count for a comment
    func getLikeCount(for commentId: UUID) async throws -> Int {
        let response = try await client.database
            .from("comment_likes")
            .select("*", head: true, count: .exact)
            .eq("comment_id", value: commentId.uuidString)
            .execute()
        return response.count ?? 0
    }

    /// Like a comment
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
        } catch let error as PostgrestError {
            if error.code == "23505" {
                return
            } else {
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
    
    // MARK: - Notification Helpers (Deprecated - Now handled by database triggers)
    
    // These functions are no longer needed as notifications are handled by database triggers
    // Keeping for reference but they should not be called
    
    // MARK: - Mention Notifications
    
    private func sendMentionNotifications(
        to mentionedUsers: [Profile],
        from mentionerId: UUID,
        comment: ReviewComment,
        contentType: String,
        contentId: String
    ) async {
        // Get mentioner's profile for display name
        let mentionerProfile = try? await client.database
            .from("profiles")
            .select()
            .eq("id", value: mentionerId.uuidString)
            .execute()
            .value as [Profile]
        
        let mentionerName = mentionerProfile?.first?.displayName ?? 
                           mentionerProfile?.first?.username ?? 
                           "Someone"
        
        // Send notifications to each mentioned user
        for mentionedUser in mentionedUsers {
            // Don't send notification if mentioning yourself
            if mentionedUser.id == mentionerId.uuidString {
                continue
            }
            
            await SocialNotificationService.shared.sendMentionNotification(
                to: mentionedUser.id,
                from: mentionerName,
                contentType: contentType,
                contentId: contentId,
                commentId: comment.id.uuidString,
                commentContent: comment.content
            )
        }
    }
} 