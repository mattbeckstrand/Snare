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
        print("🔍 [DISCOVERY SERVICE DEBUG] Fetching comments for discovery: \(discoveryId)")
        
        // First, fetch the comments with authors
        let comments: [DiscoveryComment] = try await client.database
            .from("discovery_comments")
            .select("*, author:profiles(*)")
            .eq("discovery_id", value: discoveryId)
            .order("created_at", ascending: true)
            .execute()
            .value
        
        print("🔍 [DISCOVERY SERVICE DEBUG] Fetched \(comments.count) comments")
        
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
                
                print("🔍 [DISCOVERY SERVICE DEBUG] Comment \(comment.id): found \(mentions.count) mentions")
                
                // Extract the mentioned users from the mentions
                let mentionedUsers = mentions.compactMap { mention in
                    mention.mentionedUser
                }
                
                mutableComment.mentionedUsers = mentionedUsers.isEmpty ? nil : mentionedUsers
                
                for user in mentionedUsers {
                    print("🔍 [DISCOVERY SERVICE DEBUG]   - Mentioned user: \(user.username ?? "nil") (\(user.id))")
                }
                
            } catch {
                print("❌ [DISCOVERY SERVICE DEBUG] Error fetching mentions for comment \(comment.id): \(error)")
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
        print("🔍 [DiscoveryCommentService] Starting add comment for discovery ID: \(discoveryId)")
        print("🔍 [DiscoveryCommentService] Comment content: \(content)")
        print("🔍 [DiscoveryCommentService] Parent ID: \(parentId?.uuidString ?? "nil")")
        
        let userId = try await client.auth.session.user.id
        print("🔍 [DiscoveryCommentService] Current user ID: \(userId)")
        
        print("🔍 [DiscoveryCommentService] Attempting to add discovery comment by user \(userId) to discovery \(discoveryId)")
        
        let mentionedUsernames = MentionService.shared.extractMentions(from: content)
        print("🔍 [DiscoveryCommentService] Extracted mentions: \(mentionedUsernames)")
        
        let validatedUsers = try await MentionService.shared.validateMentions(mentionedUsernames)
        print("🔍 [DiscoveryCommentService] Validated users: \(validatedUsers.map { $0.username ?? "nil" })")
        
        let insert = DiscoveryCommentInsert(
            discovery_id: discoveryId,
            author_id: userId.uuidString,
            content: content,
            parent_id: parentId?.uuidString
        )
        
        print("🔍 [DiscoveryCommentService] Comment data to insert: \(insert)")
        
        do {
            print("🔍 [DiscoveryCommentService] Attempting to insert comment into discovery_comments table...")
            let response: [DiscoveryComment] = try await client.database
                .from("discovery_comments")
                .insert(insert)
                .select("*, author:profiles(*)")
                .execute()
                .value
            
            guard let new = response.first else {
                print("❌ [DiscoveryCommentService] No comment returned from database insert")
                throw NSError(domain: "DiscoveryCommentService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Failed to add comment"])
            }
            
            print("✅ [DiscoveryCommentService] Successfully created discovery comment with id \(new.id)")
            
            if !validatedUsers.isEmpty {
                do {
                    try await MentionService.shared.saveMentions(
                        mentionedUsers: validatedUsers,
                        mentioningUserId: userId,
                        contentType: .discoveryComment,
                        contentId: new.id
                    )
                    print("✅ [DiscoveryCommentService] Saved \(validatedUsers.count) mentions for discovery comment \(new.id)")
                    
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
            
            print("✅ [DiscoveryCommentService] Comment created - notification handled by database trigger")

            notifyCommentAdded()
            
            return new
        } catch {
            print("❌ [DiscoveryCommentService] Error posting comment: \(error)")
            print("🔍 [DiscoveryCommentService] Error details: \(error.localizedDescription)")
            print("🔍 [DiscoveryCommentService] Error type: \(type(of: error))")
            throw error
        }
    }
    
    func deleteComment(commentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        // Get the comment details before deletion to update cache
        let commentToDelete: [DiscoveryComment] = try await client.database
            .from("discovery_comments")
            .select("*, author:profiles(*)")
            .eq("id", value: commentId.uuidString)
            .execute()
            .value
        
        try await client.database
            .from("discovery_comments")
            .delete()
            .eq("id", value: commentId.uuidString)
            .eq("author_id", value: userId.uuidString) // Ensure user can only delete their own comments
            .execute()
        
        // Update cache by removing the deleted comment
        if let comment = commentToDelete.first {
            if var cachedComments = commentCache[comment.discoveryId] {
                cachedComments.removeAll { $0.id == commentId }
                commentCache[comment.discoveryId] = cachedComments
            }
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
            
            print("✅ [DiscoveryCommentService] Comment like created - notification handled by database trigger")
        } catch {
            print("🔍 [DiscoveryCommentService] Error creating comment like: \(error)")
            print("🔍 [DiscoveryCommentService] Error details: \(error.localizedDescription)")
            
            // Check for duplicate error (code 23505)
            if error.localizedDescription.contains("23505") || error.localizedDescription.contains("duplicate") {
                print("🔍 [DiscoveryCommentService] Duplicate like ignored")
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