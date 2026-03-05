import Foundation
import Supabase

@MainActor
class RepostService: ObservableObject {
    static let shared = RepostService()
    private let client = SupabaseService.shared.client

    private init() {}
    
    // MARK: - Repost Operations
    
    /// Create a repost
    func createRepost(contentType: RepostContentType, contentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        let repostData = [
            "user_id": userId.uuidString,
            "content_type": contentType.rawValue,
            "content_id": contentId.uuidString
        ]
        
        do {
            let result = try await client.database
                .from("reposts")
                .insert(repostData)
                .execute()
            
            // Send push notification to original content creator
            await sendRepostNotification(contentType: contentType, contentId: contentId, from: userId.uuidString)
            
            // Notify that a repost was created
            await MainActor.run {
                NotificationCenter.default.post(name: .repostCreated, object: nil)
            }
        } catch {
            // Check for duplicate error (code 23505)
            if error.localizedDescription.contains("23505") || error.localizedDescription.contains("duplicate") {
                return
            }
            
            throw error
        }
    }
    
    /// Delete a repost
    func deleteRepost(contentType: RepostContentType, contentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        do {
            _ = try await client.database
                .from("reposts")
                .delete()
                .eq("content_type", value: contentType.rawValue)
                .eq("content_id", value: contentId.uuidString)
                .eq("user_id", value: userId.uuidString)
                .execute()
            
            // Notify that a repost was deleted for immediate UI updates
            await MainActor.run {
                let repostInfo = RepostDeletionInfo(
                    contentType: contentType,
                    contentId: contentId,
                    userId: userId
                )
                NotificationCenter.default.post(name: .repostDeleted, object: repostInfo)
            }
        } catch {
            // Check for the specific user_favorites table error
            if error.localizedDescription.contains("user_favorites") && error.localizedDescription.contains("does not exist") {
                return
            }
            
            throw error
        }
    }
    
    /// Check if the current user has reposted content
    func hasReposted(contentType: RepostContentType, contentId: UUID) async throws -> Bool {
        let userId = try await client.auth.session.user.id
        
        let response = try await client.database
            .from("reposts")
            .select("id", head: true, count: .exact)
            .eq("content_type", value: contentType.rawValue)
            .eq("content_id", value: contentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .limit(1)
            .execute()
        
        return (response.count ?? 0) > 0
    }
    
    /// Get repost count for content
    func getRepostCount(contentType: RepostContentType, contentId: UUID) async throws -> Int {
        let response = try await client.database
            .from("reposts")
            .select("*", head: true, count: .exact)
            .eq("content_type", value: contentType.rawValue)
            .eq("content_id", value: contentId.uuidString)
            .execute()
        
        return response.count ?? 0
    }
    
    // MARK: - Push Notification Helpers
    
    private func sendRepostNotification(contentType: RepostContentType, contentId: UUID, from reposterId: String) async {
        do {
            let reposterName = await getReposterName(userId: reposterId)
            
            let originalAuthorId = await getOriginalAuthorId(contentType: contentType, contentId: contentId)
            
            guard let authorId = originalAuthorId else {
                return
            }
            
            // Don't send notification if user is reposting their own content
            if authorId == reposterId {
                return
            }
            
            // Get content details for more detailed notification
            let contentDetails = await getContentDetails(contentType: contentType, contentId: contentId)
            
            if contentType == .comment {
                // For comment reposts, send a special notification that navigates to the comment
                await SocialNotificationService.shared.sendLikeNotification(
                    to: authorId,
                    from: reposterName,
                    likerId: reposterId,
                    contentType: "comment",
                    contentId: contentId.uuidString,
                    commentId: contentId.uuidString,
                    contentTitle: "Comment",
                    contentArtist: "User"
                )
            } else {
                // For review/discovery reposts, send normal repost notification
                await SocialNotificationService.shared.sendRepostNotification(
                    to: authorId,
                    from: reposterName,
                    contentType: contentType.rawValue,
                    contentId: contentId.uuidString,
                    contentTitle: contentDetails.title,
                    contentArtist: contentDetails.artist
                )
            }
        } catch {
        }
    }
    
    private func getReposterName(userId: String) async -> String {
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
        }
        return "Someone"
    }
    
    private func getOriginalAuthorId(contentType: RepostContentType, contentId: UUID) async -> String? {
        do {
            switch contentType {
            case .review:
                let review: [UserFavorite] = try await client.database
                    .from("reviews")
                    .select()
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                guard let reviewData = review.first else {
                    return nil
                }
                return reviewData.userId
                
            case .discovery:
                let discovery: [Discovery] = try await client.database
                    .from("discoveries")
                    .select()
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                guard let discoveryData = discovery.first else {
                    return nil
                }
                return discoveryData.userId
                
            case .comment:
                // For comments, we need to get the author of the comment
                // First try review_comments
                let reviewComment: [ReviewComment] = try await client.database
                    .from("review_comments")
                    .select()
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                if let commentData = reviewComment.first {
                    return commentData.authorId.uuidString
                }
                
                // If not found in review_comments, try discovery_comments
                let discoveryComment: [DiscoveryComment] = try await client.database
                    .from("discovery_comments")
                    .select()
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                if let commentData = discoveryComment.first {
                    return commentData.authorId.uuidString
                }
                
                return nil
            }
        } catch {
            return nil
        }
    }
    
    private func getContentDetails(contentType: RepostContentType, contentId: UUID) async -> (title: String, artist: String) {
        do {
            switch contentType {
            case .review:
                let review: [UserFavorite] = try await client.database
                    .from("reviews")
                    .select()
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                guard let reviewData = review.first else {
                    return (title: "Unknown Song", artist: "Unknown Artist")
                }
                return (title: reviewData.title ?? "Unknown Song", artist: reviewData.artist ?? "Unknown Artist")
                
            case .discovery:
                let discovery: [Discovery] = try await client.database
                    .from("discoveries")
                    .select()
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                guard let discoveryData = discovery.first else {
                    return (title: "Unknown Song", artist: "Unknown Artist")
                }
                return (title: discoveryData.title ?? "Unknown Song", artist: discoveryData.artist ?? "Unknown Artist")
                
            case .comment:
                // For comments, we'll return a generic message since comments don't have titles/artists
                return (title: "Comment", artist: "User")
            }
        } catch {
            return (title: "Unknown Song", artist: "Unknown Artist")
        }
    }
    
    /// Get all reposts by a user (for profile replies tab)
    func getUserReposts(userId: UUID, limit: Int = 50, offset: Int = 0) async throws -> [Repost] {
        // First get the basic repost data
        let reposts: [Repost] = try await client.database
            .from("reposts")
            .select("*, user:profiles!user_id(*)")
            .eq("user_id", value: userId.uuidString)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        
        // Now fetch the related content for each repost
        var enrichedReposts: [Repost] = []
        
        for repost in reposts {
            do {
                let enrichedRepost = try await fetchRepostWithContent(repost)
                enrichedReposts.append(enrichedRepost)
            } catch {
                // Add the repost without content if we can't fetch it
                enrichedReposts.append(repost)
            }
        }
        
        return enrichedReposts
    }

    /// Enrich reposts for home feed use-cases.
    /// Keeps review/discovery reposts and skips comment reposts (current home-feed behavior).
    func enrichForHomeFeed(_ reposts: [Repost]) async -> [Repost] {
        await withTaskGroup(of: Repost?.self, returning: [Repost].self) { group in
            for repost in reposts {
                group.addTask {
                    await self.enrichSingleForHomeFeed(repost)
                }
            }

            var enriched: [Repost] = []
            for await candidate in group {
                if let candidate {
                    enriched.append(candidate)
                }
            }
            return enriched
        }
    }
    
    /// Fetch related content for a repost
    private func fetchRepostWithContent(_ repost: Repost) async throws -> Repost {
        switch repost.contentType {
        case .review:
            // Try to fetch the review
            do {
                let review = try await UnifiedReviewService.shared.fetchReviewById(repost.contentId)
                return Repost(
                    id: repost.id,
                    userId: repost.userId,
                    contentType: repost.contentType,
                    contentId: repost.contentId,
                    createdAt: repost.createdAt,
                    content: review,
                    user: repost.user
                )
            } catch {
                return repost
            }
            
        case .discovery:        
            // Try to fetch the discovery
            do {
                let discovery = try await DiscoveryService.shared.fetchDiscoveryById(repost.contentId)
                return Repost(
                    id: repost.id,
                    userId: repost.userId,
                    contentType: repost.contentType,
                    contentId: repost.contentId,
                    createdAt: repost.createdAt,
                    discovery: discovery,
                    user: repost.user
                )
            } catch {
                return repost
            }
            
        case .comment:
            // Try to fetch the comment (check both review and discovery comments)
            do {
                // First try review comment
                let reviewComments: [ReviewComment] = try await client.database
                    .from("review_comments")
                    .select("*, author:profiles(*)")
                    .eq("id", value: repost.contentId.uuidString)
                    .execute()
                    .value
                
                if let reviewComment = reviewComments.first {
                    return Repost(
                        id: repost.id,
                        userId: repost.userId,
                        contentType: repost.contentType,
                        contentId: repost.contentId,
                        createdAt: repost.createdAt,
                        comment: reviewComment,
                        user: repost.user
                    )
                }
                
                // If that fails, try discovery comment
                let discoveryComments: [DiscoveryComment] = try await client.database
                    .from("discovery_comments")
                    .select("*, author:profiles(*)")
                    .eq("id", value: repost.contentId.uuidString)
                    .execute()
                    .value
                
                if let discoveryComment = discoveryComments.first {
                    return Repost(
                        id: repost.id,
                        userId: repost.userId,
                        contentType: repost.contentType,
                        contentId: repost.contentId,
                        createdAt: repost.createdAt,
                        discoveryComment: discoveryComment,
                        user: repost.user
                    )
                }
                
                return repost
            } catch {
                return repost
            }
        }
    }

    private func enrichSingleForHomeFeed(_ repost: Repost) async -> Repost? {
        switch repost.contentType {
        case .review:
            if let review = try? await UnifiedReviewService.shared.fetchReviewById(repost.contentId) {
                return Repost(
                    id: repost.id,
                    userId: repost.userId,
                    contentType: repost.contentType,
                    contentId: repost.contentId,
                    createdAt: repost.createdAt,
                    content: review,
                    discovery: nil,
                    comment: nil,
                    discoveryComment: nil,
                    user: repost.user
                )
            }
            return nil
        case .discovery:
            if let discovery = try? await DiscoveryService.shared.fetchDiscoveryById(repost.contentId) {
                return Repost(
                    id: repost.id,
                    userId: repost.userId,
                    contentType: repost.contentType,
                    contentId: repost.contentId,
                    createdAt: repost.createdAt,
                    content: nil,
                    discovery: discovery,
                    comment: nil,
                    discoveryComment: nil,
                    user: repost.user
                )
            }
            return nil
        case .comment:
            return nil
        }
    }
    
    /// Get repost count for a user (for profile tab)
    func getUserRepostCount(userId: UUID) async throws -> Int {
        let response = try await client.database
            .from("reposts")
            .select("*", head: true, count: .exact)
            .eq("user_id", value: userId.uuidString)
            .execute()
        
        return response.count ?? 0
    }
}

// MARK: - Supporting Types

struct RepostDeletionInfo {
    let contentType: RepostContentType
    let contentId: UUID
    let userId: UUID
    
    init(contentType: RepostContentType, contentId: UUID, userId: UUID) {
        self.contentType = contentType
        self.contentId = contentId
        self.userId = userId
    }
}

enum RepostContentType: String, CaseIterable, Codable {
    case review = "review"
    case discovery = "discovery"
    case comment = "comment"
}

struct Repost: Codable, Identifiable {
    let id: UUID
    let userId: UUID
    let contentType: RepostContentType
    let contentId: UUID
    let createdAt: Date
    
    // Optional related content (for profile display)
    let content: UserFavorite?
    let discovery: Discovery?
    let comment: ReviewComment?
    let user: Profile?
    let discoveryComment: DiscoveryComment?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case contentType = "content_type"
        case contentId = "content_id"
        case createdAt = "created_at"
        case content
        case user
        case discovery
        case comment
        case discoveryComment = "discovery_comment"
    }
    
    // Custom initializer for creating enriched reposts
    init(id: UUID, userId: UUID, contentType: RepostContentType, contentId: UUID, createdAt: Date, content: UserFavorite? = nil, discovery: Discovery? = nil, comment: ReviewComment? = nil, discoveryComment: DiscoveryComment? = nil, user: Profile? = nil) {
        self.id = id
        self.userId = userId
        self.contentType = contentType
        self.contentId = contentId
        self.createdAt = createdAt
        self.content = content
        self.discovery = discovery
        self.comment = comment
        self.discoveryComment = discoveryComment
        self.user = user
    }
    
    // Convenience initializer for basic reposts from database
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(UUID.self, forKey: .id)
        userId = try container.decode(UUID.self, forKey: .userId)
        contentType = try container.decode(RepostContentType.self, forKey: .contentType)
        contentId = try container.decode(UUID.self, forKey: .contentId)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        
        // Decode optional properties with proper defaults
        content = try container.decodeIfPresent(UserFavorite.self, forKey: .content)
        discovery = try container.decodeIfPresent(Discovery.self, forKey: .discovery)
        comment = try container.decodeIfPresent(ReviewComment.self, forKey: .comment)
        user = try container.decodeIfPresent(Profile.self, forKey: .user)
        discoveryComment = try container.decodeIfPresent(DiscoveryComment.self, forKey: .discoveryComment)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(id, forKey: .id)
        try container.encode(userId, forKey: .userId)
        try container.encode(contentType, forKey: .contentType)
        try container.encode(contentId, forKey: .contentId)
        try container.encode(createdAt, forKey: .createdAt)
        
        // Encode optional properties
        try container.encodeIfPresent(content, forKey: .content)
        try container.encodeIfPresent(discovery, forKey: .discovery)
        try container.encodeIfPresent(comment, forKey: .comment)
        try container.encodeIfPresent(user, forKey: .user)
        try container.encodeIfPresent(discoveryComment, forKey: .discoveryComment)
    }
} 
