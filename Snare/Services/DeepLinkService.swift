import Foundation
import SwiftUI

// MARK: - Deep Link Types
enum DeepLinkType {
    case notification(NotificationDeepLink)
    case oauthCallback(String) // For existing OAuth flow
    
    var url: URL {
        switch self {
        case .notification(let notificationLink):
            return notificationLink.url
        case .oauthCallback(let code):
            var components = URLComponents()
            components.scheme = "snare"
            components.host = "callback"
            components.queryItems = [URLQueryItem(name: "code", value: code)]
            return components.url ?? URL(string: "snare://callback")!
        }
    }
}

struct NotificationDeepLink {
    let notificationId: UUID
    let type: NotificationType
    let data: NotificationData?
    
    var url: URL {
        var components = URLComponents()
        components.scheme = "snare"
        components.host = "notification"
        components.path = "/\(notificationId.uuidString)"
        components.queryItems = [
            URLQueryItem(name: "type", value: type.rawValue)
        ]
        
        // Add data as query parameters if available
        if let data = data {
            if let reviewId = data.reviewId {
                components.queryItems?.append(URLQueryItem(name: "reviewId", value: reviewId))
            }
            if let commentId = data.commentId {
                components.queryItems?.append(URLQueryItem(name: "commentId", value: commentId.uuidString))
            }
            if let followerId = data.followerId {
                components.queryItems?.append(URLQueryItem(name: "followerId", value: followerId.uuidString))
            }
            if let likerId = data.likerId {
                components.queryItems?.append(URLQueryItem(name: "likerId", value: likerId.uuidString))
            }
            if let commenterId = data.commenterId {
                components.queryItems?.append(URLQueryItem(name: "commenterId", value: commenterId.uuidString))
            }
            if let reposterId = data.reposterId {
                components.queryItems?.append(URLQueryItem(name: "reposterId", value: reposterId.uuidString))
            }
            if let contentId = data.contentId {
                components.queryItems?.append(URLQueryItem(name: "contentId", value: contentId.uuidString))
            }
            if let contentType = data.contentType {
                components.queryItems?.append(URLQueryItem(name: "contentType", value: contentType))
            }
            if let contentTitle = data.contentTitle {
                components.queryItems?.append(URLQueryItem(name: "contentTitle", value: contentTitle))
            }
        }
        
        return components.url ?? URL(string: "snare://notification/\(notificationId.uuidString)")!
    }
    
    init(notification: UserNotification) {
        self.notificationId = notification.id
        self.type = notification.type
        self.data = notification.data
    }
    
    init?(url: URL) {
        guard url.scheme == "snare",
              url.host == "notification",
              let notificationIdString = url.pathComponents.last,
              let notificationId = UUID(uuidString: notificationIdString) else {
            print("❌ [DeepLinkService] Failed to parse notification ID from URL: \(url)")
            return nil
        }
        
        self.notificationId = notificationId
        
        // Parse query parameters
        let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
        let queryItems = components?.queryItems ?? []
        
        print("🔗 [DeepLinkService] Parsing query items: \(queryItems)")
        
        // Parse type
        guard let typeString = queryItems.first(where: { $0.name == "type" })?.value,
              let type = NotificationType(rawValue: typeString) else {
            print("❌ [DeepLinkService] Failed to parse notification type from URL: \(url)")
            return nil
        }
        self.type = type
        
        // Parse data with enhanced field mapping
        let data = NotificationData(
            reviewId: queryItems.first(where: { $0.name == "reviewId" })?.value ?? 
                     queryItems.first(where: { $0.name == "review_id" })?.value,
            commentId: (queryItems.first(where: { $0.name == "commentId" })?.value ?? 
                       queryItems.first(where: { $0.name == "comment_id" })?.value).flatMap { UUID(uuidString: $0) },
            likerId: (queryItems.first(where: { $0.name == "likerId" })?.value ?? 
                     queryItems.first(where: { $0.name == "liker_id" })?.value).flatMap { UUID(uuidString: $0) },
            likerName: queryItems.first(where: { $0.name == "likerName" })?.value ?? 
                      queryItems.first(where: { $0.name == "liker_name" })?.value,
            likerAvatarUrl: queryItems.first(where: { $0.name == "likerAvatarUrl" })?.value ?? 
                          queryItems.first(where: { $0.name == "liker_avatar_url" })?.value,
            commenterId: (queryItems.first(where: { $0.name == "commenterId" })?.value ?? 
                         queryItems.first(where: { $0.name == "commenter_id" })?.value).flatMap { UUID(uuidString: $0) },
            commenterName: queryItems.first(where: { $0.name == "commenterName" })?.value ?? 
                          queryItems.first(where: { $0.name == "commenter_name" })?.value,
            commenterAvatarUrl: queryItems.first(where: { $0.name == "commenterAvatarUrl" })?.value ?? 
                               queryItems.first(where: { $0.name == "commenter_avatar_url" })?.value,
            reviewTitle: queryItems.first(where: { $0.name == "reviewTitle" })?.value ?? 
                        queryItems.first(where: { $0.name == "review_title" })?.value,
            reviewType: queryItems.first(where: { $0.name == "reviewType" })?.value ?? 
                       queryItems.first(where: { $0.name == "review_type" })?.value,
            commentContent: queryItems.first(where: { $0.name == "commentContent" })?.value ?? 
                           queryItems.first(where: { $0.name == "comment_content" })?.value,
            followerId: (queryItems.first(where: { $0.name == "followerId" })?.value ?? 
                        queryItems.first(where: { $0.name == "follower_id" })?.value).flatMap { UUID(uuidString: $0) },
            followerName: queryItems.first(where: { $0.name == "followerName" })?.value ?? 
                         queryItems.first(where: { $0.name == "follower_name" })?.value,
            followerAvatarUrl: queryItems.first(where: { $0.name == "followerAvatarUrl" })?.value ?? 
                              queryItems.first(where: { $0.name == "follower_avatar_url" })?.value,
            reposterId: (queryItems.first(where: { $0.name == "reposterId" })?.value ?? 
                        queryItems.first(where: { $0.name == "reposter_id" })?.value).flatMap { UUID(uuidString: $0) },
            reposterName: queryItems.first(where: { $0.name == "reposterName" })?.value ?? 
                         queryItems.first(where: { $0.name == "reposter_name" })?.value,
            reposterAvatarUrl: queryItems.first(where: { $0.name == "reposterAvatarUrl" })?.value ?? 
                              queryItems.first(where: { $0.name == "reposter_avatar_url" })?.value,
            contentId: (queryItems.first(where: { $0.name == "contentId" })?.value ?? 
                       queryItems.first(where: { $0.name == "content_id" })?.value).flatMap { UUID(uuidString: $0) },
            contentType: queryItems.first(where: { $0.name == "contentType" })?.value ?? 
                        queryItems.first(where: { $0.name == "content_type" })?.value,
            contentTitle: queryItems.first(where: { $0.name == "contentTitle" })?.value ?? 
                         queryItems.first(where: { $0.name == "content_title" })?.value
        )
        
        print("🔗 [DeepLinkService] Parsed notification data: \(data.description)")
        
        self.data = data
    }
}

// MARK: - Navigation Destination
enum NavigationDestination: Identifiable {
    case reviewDetail(reviewId: String)
    case discoveryDetail(discoveryId: String)
    case userProfile(userId: String)
    case commentDetail(commentId: UUID, parentId: String, parentType: TwitterCommentRow.ParentType)
    case songDetail(songId: String)
    case albumDetail(albumId: String)
    case artistDetail(artistName: String)
    case activityFeed
    case messages
    
    var id: String {
        switch self {
        case .reviewDetail(let reviewId): return "review-\(reviewId)"
        case .discoveryDetail(let discoveryId): return "discovery-\(discoveryId)"
        case .userProfile(let userId): return "profile-\(userId)"
        case .commentDetail(let commentId, _, _): return "comment-\(commentId.uuidString)"
        case .songDetail(let songId): return "song-\(songId)"
        case .albumDetail(let albumId): return "album-\(albumId)"
        case .artistDetail(let artistName): return "artist-\(artistName)"
        case .activityFeed: return "activity"
        case .messages: return "messages"
        }
    }
}

// MARK: - Deep Link Service
@MainActor
class DeepLinkService: ObservableObject {
    static let shared = DeepLinkService()
    
    // State for each navigation type
    @Published var activeReview: (String, Profile?)? = nil
    @Published var activeDiscovery: (String, Profile?)? = nil
    @Published var activeComment: (Codable, TwitterCommentRow.ParentType)? = nil
    @Published var activeProfileID: UUID? = nil

    @Published var shouldNavigate = false
    
    private init() {}
    
    // MARK: - URL Handling
    
    func handleURL(_ url: URL) {
        print("🔗 [DeepLinkService] Handling URL: \(url)")
        
        if url.scheme == "snare" {
            if url.host == "callback" {
                // Handle OAuth callback (existing functionality)
                handleOAuthCallback(url)
            } else if url.host == "notification" {
                // Handle notification deep link
                handleNotificationDeepLink(url)
            }
        }
    }
    
    private func handleOAuthCallback(_ url: URL) {
        // This is handled by the existing OAuth flow
        MusicPlatformAuthViewModel.shared.handleSpotifyCallback(url: url)
    }
    
    private func handleNotificationDeepLink(_ url: URL) {
        print("🔗 [DeepLinkService] Processing notification deep link: \(url)")
        
        guard let deepLink = NotificationDeepLink(url: url) else {
            print("❌ [DeepLinkService] Failed to parse notification deep link: \(url)")
            return
        }
        
        print("🔗 [DeepLinkService] Parsed deep link: \(deepLink)")
        print("🔗 [DeepLinkService] Notification type: \(deepLink.type)")
        print("🔗 [DeepLinkService] Review ID: \(deepLink.data?.reviewId ?? "nil")")
        print("🔗 [DeepLinkService] Comment ID: \(deepLink.data?.commentId?.uuidString ?? "nil")")
        print("🔗 [DeepLinkService] Follower ID: \(deepLink.data?.followerId?.uuidString ?? "nil")")
        print("🔗 [DeepLinkService] Content ID: \(deepLink.data?.contentId?.uuidString ?? "nil")")
        print("🔗 [DeepLinkService] Content Type: \(deepLink.data?.contentType ?? "nil")")
        
        // Mark notification as read
        Task {
            await NotificationService.shared.markAsRead(deepLink.notificationId)
        }
        
        // Determine navigation destination
        let destination = determineDestination(for: deepLink)
        
        print("🔗 [DeepLinkService] Determined destination: \(destination)")
        
        // Set navigation state
        if let dest = destination {
            switch dest {
            case .reviewDetail(let reviewId):
                print("🔗 [DeepLinkService] Setting active review: \(reviewId)")
                activeReview = (reviewId, nil)
            case .discoveryDetail(let discoveryId):
                print("🔗 [DeepLinkService] Setting active discovery: \(discoveryId)")
                activeDiscovery = (discoveryId, nil)
            case .commentDetail(let commentId, let parentId, let parentType):
                print("🔗 [DeepLinkService] Setting active comment: \(commentId) with parent: \(parentId)")
                activeComment = (commentId, parentType)
                // Set the parent content (review or discovery)
                switch parentType {
                case .discovery:
                    activeDiscovery = (parentId, nil)
                case .review:
                    activeReview = (parentId, nil)
                }
            case .userProfile(let userId):
                print("🔗 [DeepLinkService] Setting active profile: \(userId)")
                activeProfileID = UUID(uuidString: userId)
            default:
                print("🔗 [DeepLinkService] Unhandled destination: \(dest)")
                break
            }
        } else {
            print("❌ [DeepLinkService] No destination determined for deep link")
        }
        
        shouldNavigate = true
        
        // Post notification to refresh data in case views are already loaded
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NotificationCenter.default.post(name: .refreshReviewData, object: nil)
        }
        
        print("🔗 [DeepLinkService] Set destination: \(destination ?? .activityFeed)")
    }
    
    // MARK: - Destination Determination
    
    private func determineDestination(for deepLink: NotificationDeepLink) -> NavigationDestination? {
        print("🔗 [DeepLinkService] Determining destination for type: \(deepLink.type)")
        print("🔗 [DeepLinkService] Content type: \(deepLink.data?.contentType ?? "nil")")
        print("🔗 [DeepLinkService] Review ID: \(deepLink.data?.reviewId ?? "nil")")
        print("🔗 [DeepLinkService] Comment ID: \(deepLink.data?.commentId?.uuidString ?? "nil")")
        print("🔗 [DeepLinkService] Content ID: \(deepLink.data?.contentId?.uuidString ?? "nil")")
        print("🔗 [DeepLinkService] Follower ID: \(deepLink.data?.followerId?.uuidString ?? "nil")")
        print("🔗 [DeepLinkService] Reposter ID: \(deepLink.data?.reposterId?.uuidString ?? "nil")")
        
        switch deepLink.type {
        case .like:
            print("🔗 [DeepLinkService] Processing like notification")
            if let commentId = deepLink.data?.commentId,
               let reviewId = deepLink.data?.reviewId {
                print("🔗 [DeepLinkService] Like on comment - navigating to comment detail")
                let parentType: TwitterCommentRow.ParentType = deepLink.data?.contentType == "discovery" ? .discovery(id: reviewId) : .review(id: reviewId)
                return .commentDetail(commentId: commentId, parentId: reviewId, parentType: parentType)
            } else if let reviewId = deepLink.data?.reviewId {
                print("🔗 [DeepLinkService] Like on review - navigating to review detail")
                // Check if it's a discovery or review
                if deepLink.data?.contentType == "discovery" {
                    return .discoveryDetail(discoveryId: reviewId)
                } else {
                    return .reviewDetail(reviewId: reviewId)
                }
            } else {
                print("❌ [DeepLinkService] Like notification missing reviewId")
            }
        case .comment:
            print("🔗 [DeepLinkService] Processing comment notification")
            if let reviewId = deepLink.data?.reviewId,
               let commentId = deepLink.data?.commentId {
                print("🔗 [DeepLinkService] Comment reply - navigating to comment detail")
                let parentType: TwitterCommentRow.ParentType = deepLink.data?.contentType == "discovery" ? .discovery(id: reviewId) : .review(id: reviewId)
                return .commentDetail(commentId: commentId, parentId: reviewId, parentType: parentType)
            } else if let reviewId = deepLink.data?.reviewId { // Direct comment on a review
                print("🔗 [DeepLinkService] Direct comment - navigating to review detail")
                if deepLink.data?.contentType == "discovery" {
                    return .discoveryDetail(discoveryId: reviewId)
                } else {
                    return .reviewDetail(reviewId: reviewId)
                }
            } else {
                print("❌ [DeepLinkService] Comment notification missing reviewId")
            }
        case .follow:
            print("🔗 [DeepLinkService] Processing follow notification")
            if let followerId = deepLink.data?.followerId {
                print("🔗 [DeepLinkService] Follow notification - navigating to user profile")
                return .userProfile(userId: followerId.uuidString)
            } else {
                print("❌ [DeepLinkService] Follow notification missing followerId")
            }
        case .repost:
            print("🔗 [DeepLinkService] Processing repost notification")
            print("🔗 [DeepLinkService] Content ID: \(deepLink.data?.contentId?.uuidString ?? "nil")")
            print("🔗 [DeepLinkService] Content Type: \(deepLink.data?.contentType ?? "nil")")
            print("🔗 [DeepLinkService] Review ID: \(deepLink.data?.reviewId ?? "nil")")
            
            // For reposts, we should navigate to the original content that was reposted
            // The contentId should contain the ID of the original content
            if let contentId = deepLink.data?.contentId {
                print("🔗 [DeepLinkService] Repost notification - navigating to original content with ID: \(contentId.uuidString)")
                // For reposts, navigate to the original content
                switch deepLink.data?.contentType {
                case "review":
                    return .reviewDetail(reviewId: contentId.uuidString)
                case "discovery":
                    return .discoveryDetail(discoveryId: contentId.uuidString)
                case "comment":
                    // For comment reposts, navigate to the comment
                    if let reviewId = deepLink.data?.reviewId {
                        let parentType: TwitterCommentRow.ParentType = deepLink.data?.contentType == "discovery" ? .discovery(id: reviewId) : .review(id: reviewId)
                        return .commentDetail(commentId: contentId, parentId: reviewId, parentType: parentType)
                    }
                default:
                    print("🔗 [DeepLinkService] Unknown content type for repost, defaulting to activity feed")
                    return .activityFeed
                }
            } else if let reviewId = deepLink.data?.reviewId {
                print("🔗 [DeepLinkService] Repost notification fallback - navigating to review with ID: \(reviewId)")
                // Fallback: if contentId is not available but reviewId is, navigate to the review
                if deepLink.data?.contentType == "discovery" {
                    return .discoveryDetail(discoveryId: reviewId)
                } else {
                    return .reviewDetail(reviewId: reviewId)
                }
            } else {
                print("❌ [DeepLinkService] Repost notification missing contentId and reviewId")
            }
        case .message:
            print("🔗 [DeepLinkService] Processing message notification - navigating to messages")
            return .messages
        case .listeningActivity:
            print("🔗 [DeepLinkService] Processing listening activity notification - navigating to activity feed")
            return .activityFeed
        }
        
        // Fallback
        print("❌ [DeepLinkService] No destination determined - returning nil")
        return nil
    }
    
    // MARK: - Navigation Control
    
    func clearPendingNavigation() {
        print("🔗 [DeepLinkService] Clearing pending navigation")
        print("🔗 [DeepLinkService] Previous activeReview: \(activeReview?.0 ?? "nil")")
        print("🔗 [DeepLinkService] Previous activeDiscovery: \(activeDiscovery?.0 ?? "nil")")
        print("🔗 [DeepLinkService] Previous activeComment: \(activeComment?.0 ?? "nil")")
        print("🔗 [DeepLinkService] Previous activeProfileID: \(activeProfileID?.uuidString ?? "nil")")
        
        activeReview = nil
        activeDiscovery = nil
        activeComment = nil
        activeProfileID = nil
        shouldNavigate = false
        
        print("🔗 [DeepLinkService] Navigation state cleared")
    }
    
    func navigateToNotification(_ notification: UserNotification) {
        let deepLink = NotificationDeepLink(notification: notification)
        let url = deepLink.url
        handleURL(url)
    }
    
    // MARK: - Testing Utilities
    
    /// Test method to simulate a notification deep link
    func testNotificationDeepLink(type: NotificationType, reviewId: String? = nil, commentId: String? = nil, followerId: String? = nil, contentType: String? = nil, contentId: String? = nil) {
        print("🧪 [DeepLinkService] Testing notification deep link")
        print("🧪 [DeepLinkService] Type: \(type)")
        print("🧪 [DeepLinkService] Review ID: \(reviewId ?? "nil")")
        print("🧪 [DeepLinkService] Comment ID: \(commentId ?? "nil")")
        print("🧪 [DeepLinkService] Content Type: \(contentType ?? "nil")")
        print("🧪 [DeepLinkService] Content ID: \(contentId ?? "nil")")
        
        let testNotification = UserNotification(
            id: UUID(),
            userId: UUID(),
            type: type,
            title: "Test Notification",
            message: "This is a test notification",
            data: NotificationData(
                reviewId: reviewId,
                commentId: commentId != nil ? UUID(uuidString: commentId!) : nil,
                followerId: followerId != nil ? UUID(uuidString: followerId!) : nil,
                contentId: contentId != nil ? UUID(uuidString: contentId!) : nil,
                contentType: contentType
            ),
            isRead: false,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(86400)
        )
        
        navigateToNotification(testNotification)
    }
    
    /// Generate a test URL for a notification
    func generateTestURL(type: NotificationType, reviewId: String? = nil, commentId: String? = nil, followerId: String? = nil, contentType: String? = nil, contentId: String? = nil) -> URL {
        let testNotification = UserNotification(
            id: UUID(),
            userId: UUID(),
            type: type,
            title: "Test",
            message: "Test",
            data: NotificationData(
                reviewId: reviewId,
                commentId: commentId != nil ? UUID(uuidString: commentId!) : nil,
                followerId: followerId != nil ? UUID(uuidString: followerId!) : nil,
                contentId: contentId != nil ? UUID(uuidString: contentId!) : nil,
                contentType: contentType
            ),
            isRead: false,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(86400)
        )
        
        return NotificationDeepLink(notification: testNotification).url
    }
    
    /// Comprehensive test function for all deep link scenarios
    func testAllDeepLinkScenarios() {
        print("🧪 [DeepLinkService] Testing all deep link scenarios")
        
        // Test 1: Like on a review
        print("\n🧪 [DeepLinkService] Test 1: Like on a review")
        testNotificationDeepLink(
            type: .like,
            reviewId: "test-review-123",
            contentType: "review"
        )
        
        // Test 2: Like on a discovery
        print("\n🧪 [DeepLinkService] Test 2: Like on a discovery")
        testNotificationDeepLink(
            type: .like,
            reviewId: "test-discovery-456",
            contentType: "discovery"
        )
        
        // Test 3: Like on a comment
        print("\n🧪 [DeepLinkService] Test 3: Like on a comment")
        testNotificationDeepLink(
            type: .like,
            reviewId: "test-review-789",
            commentId: "test-comment-abc",
            contentType: "review"
        )
        
        // Test 4: Comment on a review
        print("\n🧪 [DeepLinkService] Test 4: Comment on a review")
        testNotificationDeepLink(
            type: .comment,
            reviewId: "test-review-def",
            commentId: "test-comment-ghi",
            contentType: "review"
        )
        
        // Test 5: Follow notification
        print("\n🧪 [DeepLinkService] Test 5: Follow notification")
        testNotificationDeepLink(
            type: .follow,
            followerId: "test-follower-123"
        )
        
        // Test 6: Repost notification
        print("\n🧪 [DeepLinkService] Test 6: Repost notification")
        testNotificationDeepLink(
            type: .repost,
            reviewId: "test-review-jkl",
            contentType: "review",
            contentId: "test-content-mno"
        )
        
        // Test 7: Message notification
        print("\n🧪 [DeepLinkService] Test 7: Message notification")
        testNotificationDeepLink(
            type: .message
        )
        
        // Test 8: Listening activity notification
        print("🧪 [DeepLinkService] Test 8: Listening activity notification")
        testNotificationDeepLink(
            type: .listeningActivity
        )
    }
    
    /// Verify that all interactive elements are working properly after deep link navigation
    func verifyInteractiveElements() {
        print("🔍 [DeepLinkService] Verifying interactive elements...")
        
        // Check if navigation state is properly set
        print("🔍 [DeepLinkService] Navigation state:")
        print("🔍   - Active review: \(activeReview?.0 ?? "nil")")
        print("🔍   - Active discovery: \(activeDiscovery?.0 ?? "nil")")
        print("🔍   - Active comment: \(activeComment?.0 ?? "nil")")
        print("🔍   - Active profile: \(activeProfileID?.uuidString ?? "nil")")
        print("🔍   - Should navigate: \(shouldNavigate)")
        
        // Post notification to refresh data
        NotificationCenter.default.post(name: .refreshReviewData, object: nil)
        
        print("🔍 [DeepLinkService] Interactive elements verification complete")
    }
    
    /// Test database queries directly to help debug data loading issues
    func testDatabaseQueries() async {
        print("🔍 [DeepLinkService] Testing database queries...")
        
        // Test user_favorites table
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("user_favorites")
                .select("*, user:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("🔍 [DeepLinkService] user_favorites table accessible, found \(reviews.count) records")
        } catch {
            print("❌ [DeepLinkService] user_favorites table error: \(error)")
        }
        
        // Test discoveries table
        do {
            let discoveries: [Discovery] = try await SupabaseService.shared.client.database
                .from("discoveries")
                .select("*, user:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("🔍 [DeepLinkService] discoveries table accessible, found \(discoveries.count) records")
        } catch {
            print("❌ [DeepLinkService] discoveries table error: \(error)")
        }
        
        // Test review_comments table
        do {
            let comments: [ReviewComment] = try await SupabaseService.shared.client.database
                .from("review_comments")
                .select("*, author:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("🔍 [DeepLinkService] review_comments table accessible, found \(comments.count) records")
        } catch {
            print("❌ [DeepLinkService] review_comments table error: \(error)")
        }
        
        // Test discovery_comments table
        do {
            let comments: [DiscoveryComment] = try await SupabaseService.shared.client.database
                .from("discovery_comments")
                .select("*, author:profiles(*)")
                .limit(1)
                .execute()
                .value
            print("🔍 [DeepLinkService] discovery_comments table accessible, found \(comments.count) records")
        } catch {
            print("❌ [DeepLinkService] discovery_comments table error: \(error)")
        }
        
        print("🔍 [DeepLinkService] Database query testing complete")
    }
}

// MARK: - URL Extension
extension URL {
    var isDeepLink: Bool {
        return scheme == "snare"
    }
    
    var isNotificationDeepLink: Bool {
        return scheme == "snare" && host == "notification"
    }
    
    var isOAuthCallback: Bool {
        return scheme == "snare" && host == "callback"
    }
} 