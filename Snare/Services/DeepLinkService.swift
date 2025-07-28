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
            return nil
        }
        
        self.notificationId = notificationId
        
        // Parse query parameters
        let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
        let queryItems = components?.queryItems ?? []
        
        // Parse type
        guard let typeString = queryItems.first(where: { $0.name == "type" })?.value,
              let type = NotificationType(rawValue: typeString) else {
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
    @Published var targetCommentId: UUID? = nil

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
        guard let deepLink = NotificationDeepLink(url: url) else {
            return
        }
        
        // Mark notification as read
        Task {
            await NotificationService.shared.markAsRead(deepLink.notificationId)
        }
        
        // Determine navigation destination
        let destination = determineDestination(for: deepLink)
        
        // Clear existing navigation state first
        clearPendingNavigation()
        
        // Set navigation state with proper sequencing
        if let dest = destination {
            switch dest {
            case .reviewDetail(let reviewId):
                activeReview = (reviewId, nil)
                // Set target comment ID if this is a comment notification
                if deepLink.type == .comment || deepLink.type == .like {
                    targetCommentId = deepLink.data?.commentId
                }
            case .discoveryDetail(let discoveryId):
                activeDiscovery = (discoveryId, nil)
                // Set target comment ID if this is a comment notification
                if deepLink.type == .comment || deepLink.type == .like {
                    targetCommentId = deepLink.data?.commentId
                }
            case .commentDetail(let commentId, let parentId, let parentType):
                // For comment details, fetch the comment data first, then set navigation
                print("🔗 [DeepLinkService] Starting comment detail navigation")
                print("🔗 [DeepLinkService] Comment ID: \(commentId)")
                print("🔗 [DeepLinkService] Parent ID: \(parentId)")
                print("🔗 [DeepLinkService] Parent Type: \(parentType)")
                
                Task {
                    do {
                        let comment: Codable?
                        let targetCommentId: UUID
                        
                        switch parentType {
                        case .review:
                            print("🔗 [DeepLinkService] Fetching review comments for parent: \(parentId)")
                            // Fetch review comment
                            let comments = try await ReviewCommentService.shared.fetchComments(for: parentId)
                            print("🔗 [DeepLinkService] Found \(comments.count) review comments")
                            
                            // First, find the comment that was notified about
                            let notifiedComment = comments.first { $0.id == commentId }
                            
                            if let notifiedComment = notifiedComment {
                                print("🔗 [DeepLinkService] Found notified comment: \(notifiedComment)")
                                
                                // Check if this is a reply (has parentId)
                                if let replyParentId = notifiedComment.parentId {
                                    print("🔗 [DeepLinkService] Comment is a reply, navigating to parent comment: \(replyParentId)")
                                    // Find the parent comment
                                    let parentComment = comments.first { $0.id == replyParentId }
                                    if let parentComment = parentComment {
                                        print("🔗 [DeepLinkService] Found parent comment: \(parentComment)")
                                        comment = parentComment
                                        targetCommentId = replyParentId
                                    } else {
                                        print("❌ [DeepLinkService] Parent comment not found: \(replyParentId)")
                                        comment = notifiedComment
                                        targetCommentId = commentId
                                    }
                                } else {
                                    print("🔗 [DeepLinkService] Comment is not a reply, using as-is")
                                    comment = notifiedComment
                                    targetCommentId = commentId
                                }
                            } else {
                                print("❌ [DeepLinkService] Review comment not found with ID: \(commentId)")
                                print("🔗 [DeepLinkService] Available comment IDs: \(comments.map { $0.id })")
                                comment = nil
                                targetCommentId = commentId
                            }
                            
                        case .discovery:
                            print("🔗 [DeepLinkService] Fetching discovery comments for parent: \(parentId)")
                            // Fetch discovery comment
                            let comments = try await DiscoveryCommentService.shared.fetchComments(for: parentId)
                            print("🔗 [DeepLinkService] Found \(comments.count) discovery comments")
                            
                            // First, find the comment that was notified about
                            let notifiedComment = comments.first { $0.id == commentId }
                            
                            if let notifiedComment = notifiedComment {
                                print("🔗 [DeepLinkService] Found notified comment: \(notifiedComment)")
                                
                                // Check if this is a reply (has parentId)
                                if let replyParentId = notifiedComment.parentId {
                                    print("🔗 [DeepLinkService] Comment is a reply, navigating to parent comment: \(replyParentId)")
                                    // Find the parent comment
                                    let parentComment = comments.first { $0.id == replyParentId }
                                    if let parentComment = parentComment {
                                        print("🔗 [DeepLinkService] Found parent comment: \(parentComment)")
                                        comment = parentComment
                                        targetCommentId = replyParentId
                                    } else {
                                        print("❌ [DeepLinkService] Parent comment not found: \(replyParentId)")
                                        comment = notifiedComment
                                        targetCommentId = commentId
                                    }
                                } else {
                                    print("🔗 [DeepLinkService] Comment is not a reply, using as-is")
                                    comment = notifiedComment
                                    targetCommentId = commentId
                                }
                            } else {
                                print("❌ [DeepLinkService] Discovery comment not found with ID: \(commentId)")
                                print("🔗 [DeepLinkService] Available comment IDs: \(comments.map { $0.id })")
                                comment = nil
                                targetCommentId = commentId
                            }
                        }
                        
                        if let comment = comment {
                            print("🔗 [DeepLinkService] Comment found, checking if it's a direct comment or reply")
                            
                            // Check if this is a direct comment on the review (no parentId) or a reply
                            if let reviewComment = comment as? ReviewComment {
                                if reviewComment.parentId == nil {
                                    // This is a direct comment on the review - navigate to review detail with comment highlighted
                                    print("🔗 [DeepLinkService] Direct comment on review - navigating to ReviewDetailView with comment highlighted")
                                    await MainActor.run {
                                        self.activeReview = (parentId, nil)
                                        self.targetCommentId = commentId
                                        self.shouldNavigate = true
                                    }
                                } else {
                                    // This is a reply to a comment - show CommentDetailView
                                    print("🔗 [DeepLinkService] Reply to comment - showing CommentDetailView")
                                    await MainActor.run {
                                        self.activeComment = (comment, parentType)
                                        self.shouldNavigate = true
                                    }
                                }
                            } else if let discoveryComment = comment as? DiscoveryComment {
                                if discoveryComment.parentId == nil {
                                    // This is a direct comment on the discovery - navigate to discovery detail with comment highlighted
                                    print("🔗 [DeepLinkService] Direct comment on discovery - navigating to DiscoveryDetailView with comment highlighted")
                                    await MainActor.run {
                                        self.activeDiscovery = (parentId, nil)
                                        self.targetCommentId = commentId
                                        self.shouldNavigate = true
                                    }
                                } else {
                                    // This is a reply to a comment - show CommentDetailView
                                    print("🔗 [DeepLinkService] Reply to comment - showing CommentDetailView")
                                    await MainActor.run {
                                        self.activeComment = (comment, parentType)
                                        self.shouldNavigate = true
                                    }
                                }
                            } else {
                                // Fallback - show CommentDetailView
                                print("🔗 [DeepLinkService] Unknown comment type - showing CommentDetailView")
                                await MainActor.run {
                                    self.activeComment = (comment, parentType)
                                    self.shouldNavigate = true
                                }
                            }
                        } else {
                            print("❌ [DeepLinkService] Comment not found: \(commentId)")
                            // Fallback to parent content navigation
                            print("🔗 [DeepLinkService] Falling back to parent content navigation")
                            await MainActor.run {
                                switch parentType {
                                case .review:
                                    self.activeReview = (parentId, nil)
                                case .discovery:
                                    self.activeDiscovery = (parentId, nil)
                                }
                                self.shouldNavigate = true
                            }
                        }
                    } catch {
                        print("❌ [DeepLinkService] Error fetching comment: \(error)")
                        // Fallback to parent content navigation
                        await MainActor.run {
                            switch parentType {
                            case .review:
                                self.activeReview = (parentId, nil)
                            case .discovery:
                                self.activeDiscovery = (parentId, nil)
                            }
                            self.shouldNavigate = true
                        }
                    }
                }
                return // Don't set shouldNavigate here, it will be set after comment is fetched
            case .userProfile(let userId):
                activeProfileID = UUID(uuidString: userId)
            default:
                break
            }
        }
        
        shouldNavigate = true
    }
    
    // MARK: - Destination Determination
    
    private func determineDestination(for deepLink: NotificationDeepLink) -> NavigationDestination? {
        switch deepLink.type {
        case .like:
            print("🔗 [DeepLinkService] Processing like notification")
            print("🔗 [DeepLinkService] Review ID: \(deepLink.data?.reviewId ?? "nil")")
            print("🔗 [DeepLinkService] Comment ID: \(deepLink.data?.commentId?.uuidString ?? "nil")")
            print("🔗 [DeepLinkService] Content Type: \(deepLink.data?.contentType ?? "nil")")
            
            if let commentId = deepLink.data?.commentId,
               let reviewId = deepLink.data?.reviewId {
                // For comment likes, navigate to the parent content with comment highlighted
                print("🔗 [DeepLinkService] Comment like - navigating to parent content with comment highlight")
                if deepLink.data?.contentType == "discovery" {
                    return .discoveryDetail(discoveryId: reviewId)
                } else {
                    return .reviewDetail(reviewId: reviewId)
                }
            } else if let reviewId = deepLink.data?.reviewId {
                // Like on review or discovery content
                print("🔗 [DeepLinkService] Content like - navigating to detail view")
                if deepLink.data?.contentType == "discovery" {
                    print("🔗 [DeepLinkService] Navigating to discovery detail: \(reviewId)")
                    return .discoveryDetail(discoveryId: reviewId)
                } else {
                    print("🔗 [DeepLinkService] Navigating to review detail: \(reviewId)")
                    return .reviewDetail(reviewId: reviewId)
                }
            } else {
                print("❌ [DeepLinkService] Like notification missing reviewId")
            }
        case .comment:
            print("🔗 [DeepLinkService] Processing comment notification")
            print("🔗 [DeepLinkService] Review ID: \(deepLink.data?.reviewId ?? "nil")")
            print("🔗 [DeepLinkService] Comment ID: \(deepLink.data?.commentId?.uuidString ?? "nil")")
            print("🔗 [DeepLinkService] Content Type: \(deepLink.data?.contentType ?? "nil")")
            
            if let commentId = deepLink.data?.commentId,
               let reviewId = deepLink.data?.reviewId {
                // Check if this is a direct comment on the review or a reply to another comment
                // We need to fetch the comment to see if it has a parentId
                print("🔗 [DeepLinkService] Comment notification with commentId - checking if it's a reply")
                
                // For now, we'll assume it's a reply and show CommentDetailView
                // The actual logic to check if it's a direct comment vs reply will be handled
                // in the commentDetail navigation case where we fetch the comment data
                let parentType: TwitterCommentRow.ParentType = deepLink.data?.contentType == "discovery" ? .discovery(id: reviewId) : .review(id: reviewId)
                return .commentDetail(commentId: commentId, parentId: reviewId, parentType: parentType)
            } else if let reviewId = deepLink.data?.reviewId {
                // This is a comment on a review/discovery - show the parent content
                print("🔗 [DeepLinkService] Comment on content - navigating to parent content")
                if deepLink.data?.contentType == "discovery" {
                    return .discoveryDetail(discoveryId: reviewId)
                } else {
                    return .reviewDetail(reviewId: reviewId)
                }
            } else {
                print("❌ [DeepLinkService] Comment notification missing required data")
            }
        case .follow:
            if let followerId = deepLink.data?.followerId {
                return .userProfile(userId: followerId.uuidString)
            }
        case .repost:
            // For reposts, we should navigate to the original content that was reposted
            // The contentId should contain the ID of the original content
            if let contentId = deepLink.data?.contentId {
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
                    return .activityFeed
                }
            } else if let reviewId = deepLink.data?.reviewId {
                // Fallback: if contentId is not available but reviewId is, navigate to the review
                if deepLink.data?.contentType == "discovery" {
                    return .discoveryDetail(discoveryId: reviewId)
                } else {
                    return .reviewDetail(reviewId: reviewId)
                }
            }
        case .message:
            return .messages
        case .listeningActivity:
            return .activityFeed
        }
        
        // Fallback
        return nil
    }
    
    // MARK: - Navigation Control
    
    func clearPendingNavigation() {
        activeReview = nil
        activeDiscovery = nil
        activeComment = nil
        activeProfileID = nil
        // Don't clear targetCommentId here - let the detail views handle it when the sheet is dismissed
        shouldNavigate = false
    }
    
    /// Completely reset all deep link state to prevent any stale navigation
    func resetAllState() {
        activeReview = nil
        activeDiscovery = nil
        activeComment = nil
        activeProfileID = nil
        targetCommentId = nil
        shouldNavigate = false
        print("🔗 [DeepLinkService] All state reset")
    }
    
    func navigateToNotification(_ notification: UserNotification) {
        let deepLink = NotificationDeepLink(notification: notification)
        let url = deepLink.url
        handleURL(url)
    }
    
    // MARK: - Testing Utilities
    
    /// Test method to simulate a notification deep link
    func testNotificationDeepLink(type: NotificationType, reviewId: String? = nil, commentId: String? = nil, followerId: String? = nil, contentType: String? = nil, contentId: String? = nil) {

        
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
        // Test 1: Like on a review
        testNotificationDeepLink(
            type: .like,
            reviewId: "test-review-123",
            contentType: "review"
        )
        
        // Test 2: Like on a discovery
        testNotificationDeepLink(
            type: .like,
            reviewId: "test-discovery-456",
            contentType: "discovery"
        )
        
        // Test 3: Like on a comment
        testNotificationDeepLink(
            type: .like,
            reviewId: "test-review-789",
            commentId: "test-comment-abc",
            contentType: "review"
        )
        
        // Test 4: Comment on a review
        testNotificationDeepLink(
            type: .comment,
            reviewId: "test-review-def",
            commentId: "test-comment-ghi",
            contentType: "review"
        )
        
        // Test 5: Follow notification
        testNotificationDeepLink(
            type: .follow,
            followerId: "test-follower-123"
        )
        
        // Test 6: Repost notification
        testNotificationDeepLink(
            type: .repost,
            reviewId: "test-review-jkl",
            contentType: "review",
            contentId: "test-content-mno"
        )
        
        // Test 7: Message notification
        testNotificationDeepLink(
            type: .message
        )
        
        // Test 8: Listening activity notification
        testNotificationDeepLink(
            type: .listeningActivity
        )
    }
    
    /// Verify that all interactive elements are working properly after deep link navigation
    func verifyInteractiveElements() {
        // Removed the refreshReviewData notification as it was causing random reviews to appear
        // The views should handle their own data loading without this global notification
    }
    
    /// Test database queries directly to help debug data loading issues
    func testDatabaseQueries() async {
        // Test user_favorites table
        do {
            let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                .from("user_favorites")
                .select("*, user:profiles(*)")
                .limit(1)
                .execute()
                .value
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
        } catch {
            print("❌ [DeepLinkService] discovery_comments table error: \(error)")
        }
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