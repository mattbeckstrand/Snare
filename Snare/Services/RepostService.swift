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
        let userId = try await client.auth.session.user.id
        
        let repostData = [
            "user_id": userId.uuidString,
            "content_type": contentType.rawValue,
            "content_id": contentId.uuidString
        ]
        
        print("[DEBUG] RepostService: Creating repost - type: \(contentType.rawValue), contentId: \(contentId)")
        print("[DEBUG] RepostService: Repost data: \(repostData)")
        
        do {
            let result = try await client.database
                .from("reposts")
                .insert(repostData)
                .execute()
            
            print("[DEBUG] RepostService: Repost created successfully")
            print("[DEBUG] RepostService: Insert result: \(result)")
            
            // Send push notification to original content creator
            await sendRepostNotification(contentType: contentType, contentId: contentId, from: userId.uuidString)
            
            // Notify that a repost was created
            await MainActor.run {
                NotificationCenter.default.post(name: .repostCreated, object: nil)
            }
        } catch let error as PostgrestError {
            if error.code == "23505" {
                // Duplicate repost, ignore
                print("[DEBUG] RepostService: Duplicate repost ignored")
                return
            } else {
                print("[DEBUG] RepostService: Error creating repost: \(error)")
                throw error
            }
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
                .select("display_name, username")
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
                    .from("user_favorites")
                    .select("user_id")
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                return review.first?.userId
                
            case .discovery:
                let discovery: [Discovery] = try await client.database
                    .from("discoveries")
                    .select("user_id")
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                return discovery.first?.userId
                
            case .comment:
                // Check both review comments and discovery comments
                let reviewComment: [ReviewComment] = try await client.database
                    .from("review_comments")
                    .select("author_id")
                    .eq("id", value: contentId.uuidString)
                    .execute()
                    .value
                
                if let comment = reviewComment.first {
                    return comment.authorId.uuidString
                }
                
                let discoveryComment: [DiscoveryComment] = try await client.database
                    .from("discovery_comments")
                    .select("author_id")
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
        print("[DEBUG] RepostService: Fetching reposts for user \(userId)")
        
        // First get the basic repost data
        let reposts: [Repost] = try await client.database
            .from("reposts")
            .select("*")
            .eq("user_id", value: userId.uuidString)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        
        // Debug: Check raw data from database
        print("[DEBUG] RepostService: Raw repost data from database:")
        for (index, repost) in reposts.enumerated() {
            print("[DEBUG] RepostService: Raw repost \(index + 1):")
            print("  - id: \(repost.id)")
            print("  - userId: \(repost.userId)")
            print("  - contentType: \(repost.contentType.rawValue)")
            print("  - contentId: \(repost.contentId)")
            print("  - createdAt: \(repost.createdAt)")
        }
        
        print("[DEBUG] RepostService: Found \(reposts.count) reposts")
        
        // Debug: Print each repost's details
        for (index, repost) in reposts.enumerated() {
            print("[DEBUG] RepostService: Repost \(index + 1): id=\(repost.id), type=\(repost.contentType.rawValue), contentId=\(repost.contentId)")
        }
        
        // Now fetch the related content for each repost
        var enrichedReposts: [Repost] = []
        
        for repost in reposts {
            do {
                let enrichedRepost = try await fetchRepostWithContent(repost)
                enrichedReposts.append(enrichedRepost)
                
                // Debug: Check what was enriched
                print("[DEBUG] RepostService: Enriched repost \(repost.id):")
                print("  - content: \(enrichedRepost.content != nil ? "✅" : "❌")")
                print("  - discovery: \(enrichedRepost.discovery != nil ? "✅" : "❌")")
                print("  - comment: \(enrichedRepost.comment != nil ? "✅" : "❌")")
                print("  - discoveryComment: \(enrichedRepost.discoveryComment != nil ? "✅" : "❌")")
            } catch {
                print("[DEBUG] RepostService: Error fetching content for repost \(repost.id): \(error)")
                // Add the repost without content if we can't fetch it
                enrichedReposts.append(repost)
            }
        }
        
        print("[DEBUG] RepostService: Returning \(enrichedReposts.count) enriched reposts")
        return enrichedReposts
    }
    
    /// Fetch related content for a repost
    private func fetchRepostWithContent(_ repost: Repost) async throws -> Repost {
        print("[DEBUG] RepostService: Fetching content for repost \(repost.id), type: \(repost.contentType.rawValue), contentId: \(repost.contentId)")
        
        switch repost.contentType {
        case .review:
            // Try to fetch the review
            do {
                print("[DEBUG] RepostService: Attempting to fetch review \(repost.contentId)")
                let review = try await UnifiedReviewService.shared.fetchReviewById(repost.contentId)
                print("[DEBUG] RepostService: Successfully fetched review: \(review?.title ?? "nil")")
                return Repost(
                    id: repost.id,
                    userId: repost.userId,
                    contentType: repost.contentType,
                    contentId: repost.contentId,
                    createdAt: repost.createdAt,
                    content: review,
                    discovery: nil,
                    comment: nil,
                    discoveryComment: nil
                )
            } catch {
                print("[DEBUG] RepostService: Could not fetch review \(repost.contentId): \(error)")
                return repost
            }
            
        case .discovery:
            // Try to fetch the discovery
            do {
                print("[DEBUG] RepostService: Attempting to fetch discovery \(repost.contentId)")
                let discovery = try await DiscoveryService.shared.fetchDiscoveryById(repost.contentId)
                print("[DEBUG] RepostService: Successfully fetched discovery: \(discovery?.title ?? "nil")")
                return Repost(
                    id: repost.id,
                    userId: repost.userId,
                    contentType: repost.contentType,
                    contentId: repost.contentId,
                    createdAt: repost.createdAt,
                    content: nil,
                    discovery: discovery,
                    comment: nil,
                    discoveryComment: nil
                )
            } catch {
                print("[DEBUG] RepostService: Could not fetch discovery \(repost.contentId): \(error)")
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
                        discoveryComment: nil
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
                        discoveryComment: discoveryComment
                    )
                }
                
                print("[DEBUG] RepostService: Could not fetch comment \(repost.contentId)")
                return repost
            } catch {
                print("[DEBUG] RepostService: Error fetching comment \(repost.contentId): \(error)")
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
    let discoveryComment: DiscoveryComment?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case contentType = "content_type"
        case contentId = "content_id"
        case createdAt = "created_at"
        case content
        case discovery
        case comment
        case discoveryComment = "discovery_comment"
    }
    
    // Custom initializer for creating enriched reposts
    init(id: UUID, userId: UUID, contentType: RepostContentType, contentId: UUID, createdAt: Date, content: UserFavorite? = nil, discovery: Discovery? = nil, comment: ReviewComment? = nil, discoveryComment: DiscoveryComment? = nil) {
        self.id = id
        self.userId = userId
        self.contentType = contentType
        self.contentId = contentId
        self.createdAt = createdAt
        self.content = content
        self.discovery = discovery
        self.comment = comment
        self.discoveryComment = discoveryComment
    }
} 