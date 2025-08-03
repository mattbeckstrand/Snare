import Foundation
import Supabase

// Import required models and services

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

    // MARK: - Lightweight in-memory cache
    private var commentCache: [String: [DiscoveryComment]] = [:]

    // MARK: - CRUD
    
    /// Fetch comments for a discovery
    func fetchComments(for discoveryId: String) async throws -> [DiscoveryComment] {
        // First, fetch the comments with authors
        let comments: [DiscoveryComment] = try await client.database
            .from("discovery_comments")
            .select("*, author:profiles(*)")
            .eq("discovery_id", value: discoveryId)
            .order("created_at", ascending: true)
            .execute()
            .value
        
        // For each comment, fetch its mentioned users separately
        var commentsWithMentions: [DiscoveryComment] = []
        
        for comment in comments {
            var mutableComment = comment
            
            do {
                // Fetch mentions for this specific comment
                let mentions: [Mention] = try await client.database
                    .from("mentions")
                    .select("*, mentioned_user:profiles!mentioned_user_id(*)")
                    .eq("content_id", value: comment.id.uuidString)
                    .eq("content_type", value: "discovery_comment")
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

    /// Prefetch comments for a discovery and keep them in memory so they are ready when the user opens the detail view.
    @discardableResult
    func prefetchComments(for discoveryId: String) async throws -> [DiscoveryComment] {
        // If cached already, return immediately to avoid duplicate network work
        if let cached = commentCache[discoveryId] { return cached }
        let fetched = try await fetchComments(for: discoveryId)
        commentCache[discoveryId] = fetched
        return fetched
    }

    /// Return cached comments if they exist (nil otherwise)
    func cachedComments(for discoveryId: String) -> [DiscoveryComment]? {
        commentCache[discoveryId]
    }
    
    /// Clear cache for a specific discovery (useful for ensuring fresh data)
    func clearCache(for discoveryId: String) {
        commentCache.removeValue(forKey: discoveryId)
    }
    
    /// Clear all cache
    func clearAllCache() {
        commentCache.removeAll()
    }
    func addComment(discoveryId: String, content: String, parentId: UUID? = nil) async throws -> DiscoveryComment {
        let userId = try await client.auth.session.user.id
        
        let mentionedUsernames = MentionService.shared.extractMentions(from: content)
        
        let validatedUsers = try await MentionService.shared.validateMentions(mentionedUsernames)
        
        let insert = DiscoveryCommentInsert(
            discovery_id: discoveryId,
            author_id: userId.uuidString,
            content: content,
            parent_id: parentId?.uuidString
        )
        
        do {
            let response: [DiscoveryComment] = try await client.database
                .from("discovery_comments")
                .insert(insert)
                .select("*, author:profiles(*)")
                .execute()
                .value
            
            guard let new = response.first else {
                throw NSError(domain: "DiscoveryCommentService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to add comment"])
            }
            
            if !validatedUsers.isEmpty {
                do {
                    try await MentionService.shared.saveMentions(
                        mentionedUsers: validatedUsers,
                        mentioningUserId: userId,
                        contentType: .discoveryComment,
                        contentId: new.id
                    )
                    
                    await sendMentionNotifications(
                        to: validatedUsers,
                        from: userId,
                        comment: new,
                        contentType: "discovery",
                        contentId: discoveryId
                    )
                } catch {
                    print("❌ [DiscoveryCommentService] Failed to save mentions for discovery comment: \(error)")
                }
            }
            
            if var cachedComments = commentCache[discoveryId] {
                cachedComments.append(new)
                commentCache[discoveryId] = cachedComments
            }
            
            // Send notification to discovery author (if not commenting on own discovery)
            await sendCommentNotification(comment: new, discoveryId: discoveryId)
            
            notifyCommentAdded()
            
            return new
        } catch {
            print("❌ [DiscoveryCommentService] Error adding comment: \(error)")
            throw error
        }
    }
    
    func deleteComment(commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        print("🔍 [DiscoveryCommentService] Attempting to delete comment: \(commentId)")
        print("🔍 [DiscoveryCommentService] Current user ID: \(userId.uuidString)")
        
        // Get the comment details before deletion to update cache
        let commentToDelete: [DiscoveryComment] = try await client.database
            .from("discovery_comments")
            .select("*, author:profiles(*)")
            .eq("id", value: commentId.uuidString)
            .execute()
            .value
        
        guard let comment = commentToDelete.first else {
            print("❌ [DiscoveryCommentService] Comment not found for deletion")
            throw NSError(domain: "DiscoveryCommentService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Comment not found"])
        }
        
        print("🔍 [DiscoveryCommentService] Comment author ID: \(comment.authorId.uuidString)")
        print("🔍 [DiscoveryCommentService] Current user ID: \(userId.uuidString)")
        print("🔍 [DiscoveryCommentService] IDs match: \(comment.authorId == userId)")
        
        // Use case-insensitive comparison for the database query
        try await client.database
            .from("discovery_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString.lowercased()) // Use lowercase for consistency
            .execute()
        
        print("✅ [DiscoveryCommentService] Comment deleted successfully")
        
        // Update cache by removing the deleted comment
        if var cachedComments = commentCache[comment.discoveryId] {
            cachedComments.removeAll { $0.id == commentId }
            commentCache[comment.discoveryId] = cachedComments
        }
        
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
            
        } catch {
            print("❌ [DiscoveryCommentService] Error creating comment like: \(error)")
            
            // Check for duplicate error (code 23505)
            if error.localizedDescription.contains("23505") || error.localizedDescription.contains("duplicate") {
                return
            }
            
            throw error
        }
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
    
    // MARK: - Notification Helpers (Deprecated - Now handled by database triggers)
    
    // These functions are no longer needed as notifications are handled by database triggers
    // Keeping for reference but they should not be called
    
    // MARK: - Comment Notifications
    
    private func sendCommentNotification(comment: DiscoveryComment, discoveryId: String) async {
        do {
            // Get discovery details to find the author
            let discoveries: [Discovery] = try await client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("id", value: discoveryId)
                .execute()
                .value
            
            guard let discovery = discoveries.first,
                  let discoveryAuthor = discovery.user else {
                print("❌ [DiscoveryCommentService] Could not find discovery or author")
                return
            }
            
            // Don't send notification if commenting on own discovery
            if discoveryAuthor.id.lowercased() == comment.authorId.uuidString.lowercased() {
                print("🔔 [DiscoveryCommentService] User commenting on their own discovery, skipping notification")
                return
            }
            
            // Get commenter's profile for display name
            let commenterProfile: [Profile] = try await client.database
                .from("profiles")
                .select()
                .eq("id", value: comment.authorId.uuidString)
                .execute()
                .value
            
            guard let commenter = commenterProfile.first else {
                print("❌ [DiscoveryCommentService] Could not find commenter profile")
                return
            }
            
            let commenterName = commenter.displayName ?? commenter.username ?? "Someone"
            
            // Send notification using SocialNotificationService
            await SocialNotificationService.shared.sendCommentNotification(
                to: discoveryAuthor.id,
                from: commenterName,
                commenterId: commenter.id,
                contentType: "discovery",
                contentId: discoveryId,
                commentId: comment.id.uuidString,
                commentContent: comment.content,
                contentTitle: discovery.title,
                contentArtist: discovery.artist
            )
            
            print("✅ [DiscoveryCommentService] Comment notification sent to \(discoveryAuthor.displayName ?? discoveryAuthor.username ?? "unknown")")
            
        } catch {
            print("❌ [DiscoveryCommentService] Failed to send comment notification: \(error)")
        }
    }
    
    // MARK: - Mention Notifications
    
    private func sendMentionNotifications(
        to mentionedUsers: [Profile],
        from mentionerId: UUID,
        comment: DiscoveryComment,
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
        
        // Notifications are now handled by database trigger
        // No need to manually send notifications here
    }
} 