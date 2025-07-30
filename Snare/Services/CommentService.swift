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
    
    // MARK: - Review Comment Operations
    
    /// Add a comment to a review
    func addComment(reviewId: String, content: String, parentId: UUID? = nil) async throws -> ReviewComment {
        guard let user = AuthService.shared.session?.user else {
            throw NSError(domain: "CommentService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        print("Attempting to add comment by user \(user.id) to review \(reviewId)")
        
        let mentionedUsernames = MentionService.shared.extractMentions(from: content)
        print("Extracted mentions: \(mentionedUsernames)")
        
        let validatedUsers = try await MentionService.shared.validateMentions(mentionedUsernames)
        print("Validated users: \(validatedUsers.map { $0.username ?? "" })")
        
        let comment = ReviewCommentInsert(
            review_id: reviewId,
            author_id: user.id.uuidString,
            content: content,
            parent_id: parentId?.uuidString
        )
        
        let result: [ReviewComment] = try await client.database
            .from("review_comments")
            .insert(comment)
            .select()
            .execute()
            .value
        
        guard let newComment = result.first else {
            throw NSError(domain: "CommentService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to create comment"])
        }
        
        print("Successfully created comment with id \(newComment.id)")
        
        if !validatedUsers.isEmpty {
            do {
                try await MentionService.shared.saveMentions(
                    mentionedUsers: validatedUsers,
                    mentioningUserId: user.id,
                    contentType: .reviewComment,
                    contentId: newComment.id
                )
                print("[DEBUG] Saved \(validatedUsers.count) mentions for comment \(newComment.id)")
                
                await sendMentionNotifications(
                    to: validatedUsers,
                    from: user,
                    comment: newComment,
                    contentType: "review",
                    contentId: reviewId
                )
            } catch {
                print("[ERROR] Failed to save mentions for comment: \(error)")
            }
        }
        
        print("[DEBUG] Comment created - notification will be handled by database trigger")
        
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
    
    /// Fetch all comments for a given review
    func fetchComments(for reviewId: String) async throws -> [ReviewComment] {
        print("🔍 [COMMENT SERVICE DEBUG] Fetching comments for review: \(reviewId)")
        
        // First, fetch the comments with authors
        let comments: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*, author:profiles(*)")
            .eq("review_id", value: reviewId)
            .order("created_at", ascending: true)
            .execute()
            .value
        
        print("🔍 [COMMENT SERVICE DEBUG] Fetched \(comments.count) comments")
        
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
                
                print("🔍 [COMMENT SERVICE DEBUG] Comment \(comment.id): found \(mentions.count) mentions")
                
                // Extract the mentioned users from the mentions
                let mentionedUsers = mentions.compactMap { mention in
                    mention.mentionedUser
                }
                
                mutableComment.mentionedUsers = mentionedUsers.isEmpty ? nil : mentionedUsers
                
                for user in mentionedUsers {
                    print("🔍 [COMMENT SERVICE DEBUG]   - Mentioned user: \(user.username ?? "nil") (\(user.id))")
                }
                
            } catch {
                print("❌ [COMMENT SERVICE DEBUG] Error fetching mentions for comment \(comment.id): \(error)")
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
        
        // Get the comment details before deletion to update cache
        let commentToDelete: [ReviewComment] = try await client.database
            .from("review_comments")
            .select("*, author:profiles(*)")
            .eq("id", value: commentId.uuidString)
            .execute()
            .value
        
        try await client.database
            .from("review_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString) // Ensure user can only delete their own comments
            .execute()
        
        // Update cache by removing the deleted comment
        if let comment = commentToDelete.first {
            if var cachedComments = commentCache[comment.reviewId] {
                cachedComments.removeAll { $0.id == commentId }
                commentCache[comment.reviewId] = cachedComments
            }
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
            print("[DEBUG] Review comment like inserted successfully - notification will be handled by database trigger")
        } catch let error as PostgrestError {
            if error.code == "23505" {
                print("[DEBUG] Review comment duplicate like ignored")
                return
            } else {
                print("[DEBUG] Review comment like error: \(error)")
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
    
    // MARK: - Push Notification Helpers
    
    private func sendCommentNotification(for comment: ReviewComment) async {
        do {
            // Get review details to find the author
            let review: [UserFavorite] = try await client.database
                .from("reviews")
                .select("id, user_id, item_type, item_id, display_order, created_at, item_metadata, title, artist, album, review, rating")
                .eq("id", value: comment.reviewId)
                .execute()
                .value
            
            guard let review = review.first else { return }
            
            // Don't send notification if commenting on your own review
            let commenterId = comment.authorId.uuidString
            if commenterId == review.userId { return }
            
            let commenterName = await getCommenterName(userId: commenterId)
            
            await SocialNotificationService.shared.sendCommentNotification(
                to: review.userId,
                from: commenterName,
                commenterId: commenterId,
                contentType: "review",
                contentId: comment.reviewId,
                commentId: comment.id.uuidString,
                commentContent: comment.content
            )
        } catch {
            print("❌ [CommentService] Failed to send comment notification: \(error)")
        }
    }
    
    private func getCommenterName(userId: String) async -> String {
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
            print("❌ [CommentService] Failed to get commenter name: \(error)")
        }
        return "Someone"
    }
    
    // MARK: - Mention Notifications
    
    private func sendMentionNotifications(
        to mentionedUsers: [Profile],
        from mentioner: Supabase.User,
        comment: ReviewComment,
        contentType: String,
        contentId: String
    ) async {
        // Get mentioner's profile for display name
        let mentionerProfile = try? await client.database
            .from("profiles")
            .select()
            .eq("id", value: mentioner.id.uuidString)
            .execute()
            .value as [Profile]
        
        let mentionerName = mentionerProfile?.first?.displayName ?? 
                           mentionerProfile?.first?.username ?? 
                           "Someone"
        
        // Send notification to each mentioned user
        for mentionedUser in mentionedUsers {
            // Don't send notification if user mentions themselves
            guard mentionedUser.id != mentioner.id.uuidString else { continue }
            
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