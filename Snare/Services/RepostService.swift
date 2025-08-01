import Foundation
import Supabase

@MainActor
class RepostService: ObservableObject {
    static let shared = RepostService()
    private let client: SupabaseClient
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - Repost Operations
    
    /// Create a repost
    func createRepost(contentType: RepostContentType, contentId: UUID) async throws {
        print("🔍 [RepostService] Starting create repost for content type: \(contentType.rawValue), content ID: \(contentId)")
        
        let userId = try await client.auth.session.user.id
        print("🔍 [RepostService] Current user ID: \(userId)")
        
        let repostData = [
            "user_id": userId.uuidString,
            "content_type": contentType.rawValue,
            "content_id": contentId.uuidString
        ]
        
        print("🔍 [RepostService] Repost data to insert: \(repostData)")
        
        do {
            print("🔍 [RepostService] Attempting to insert repost into reposts table...")
            let result = try await client.database
                .from("reposts")
                .insert(repostData)
                .execute()
            print("✅ [RepostService] Repost created successfully")
            print("🔍 [RepostService] Database result: \(result)")
            
            // Send push notification to original content creator
            print("🔍 [RepostService] Sending repost notification...")
            await sendRepostNotification(contentType: contentType, contentId: contentId, from: userId.uuidString)
            
            // Notify that a repost was created
            await MainActor.run {
                NotificationCenter.default.post(name: .repostCreated, object: nil)
            }
        } catch {
            print("❌ [RepostService] Error creating repost: \(error)")
            print("🔍 [RepostService] Error details: \(error.localizedDescription)")
            print("🔍 [RepostService] Error type: \(type(of: error))")
            
            // Check for duplicate error (code 23505)
            if error.localizedDescription.contains("23505") || error.localizedDescription.contains("duplicate") {
                print("🔍 [RepostService] Duplicate repost ignored")
                return
            }
            
            throw error
        }
    }
    
    /// Delete a repost
    func deleteRepost(contentType: RepostContentType, contentId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        
        _ = try await client.database
            .from("reposts")
            .delete()
            .eq("content_type", value: contentType.rawValue)
            .eq("content_id", value: contentId.uuidString)
            .eq("user_id", value: userId.uuidString)
            .execute()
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
                print("❌ [RepostService] Could not find original author for repost")
                return
            }
            
            // Don't send notification if user is reposting their own content
            if authorId == reposterId {
                print("🔔 [RepostService] User reposting their own content, skipping notification")
                return
            }
            
            await SocialNotificationService.shared.sendRepostNotification(
                to: authorId,
                from: reposterName,
                contentType: contentType.rawValue,
                contentId: contentId.uuidString
            )
        } catch {
            print("❌ [RepostService] Failed to send repost notification: \(error)")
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
            print("❌ [RepostService] Failed to get reposter name: \(error)")
        }
        return "Someone"
    }
    
    private func getOriginalAuthorId(contentType: RepostContentType, contentId: UUID) async -> String? {
        do {
            switch contentType {
            case .review:
                let review: [UserFavorite] = try await client.database
                    .from("reviews")
                    .select("id, user_id, item_type, item_id, display_order, created_at, item_metadata, title, artist, album, review, rating")
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                return review.first?.userId
                
            case .discovery:
                let discovery: [Discovery] = try await client.database
                    .from("discoveries")
                    .select("id, user_id, item_type, item_id, title, artist, album, message, metadata, created_at")
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                return discovery.first?.userId
                
            case .comment:
                // Check both review comments and discovery comments
                let reviewComment: [ReviewComment] = try await client.database
                    .from("review_comments")
                    .select("id, author_id")
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                if let comment = reviewComment.first {
                    return comment.authorId.uuidString
                }
                
                let discoveryComment: [DiscoveryComment] = try await client.database
                    .from("discovery_comments")
                    .select("id, author_id")
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                return discoveryComment.first?.authorId.uuidString
            }
        } catch {
            print("❌ [RepostService] Failed to get original author ID: \(error)")
        }
        return nil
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
                    discovery: nil,
                    comment: nil,
                    discoveryComment: nil,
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
                    content: nil,
                    discovery: discovery,
                    comment: nil,
                    discoveryComment: nil,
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
                        content: nil,
                        discovery: nil,
                        comment: reviewComment,
                        discoveryComment: nil,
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
                        content: nil,
                        discovery: nil,
                        comment: nil,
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
} 