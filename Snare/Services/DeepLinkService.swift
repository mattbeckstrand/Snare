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
        
        // Parse data
        var data = NotificationData(
            reviewId: queryItems.first(where: { $0.name == "reviewId" })?.value,
            commentId: queryItems.first(where: { $0.name == "commentId" })?.value.flatMap { UUID(uuidString: $0) },
            likerId: queryItems.first(where: { $0.name == "likerId" })?.value.flatMap { UUID(uuidString: $0) },
            likerName: nil,
            commenterId: queryItems.first(where: { $0.name == "commenterId" })?.value.flatMap { UUID(uuidString: $0) },
            commenterName: nil,
            reviewTitle: nil,
            reviewType: nil,
            commentContent: nil,
            followerId: queryItems.first(where: { $0.name == "followerId" })?.value.flatMap { UUID(uuidString: $0) },
            followerName: nil,
            reposterId: queryItems.first(where: { $0.name == "reposterId" })?.value.flatMap { UUID(uuidString: $0) },
            reposterName: nil,
            contentId: queryItems.first(where: { $0.name == "contentId" })?.value.flatMap { UUID(uuidString: $0) },
            contentType: queryItems.first(where: { $0.name == "contentType" })?.value,
            contentTitle: queryItems.first(where: { $0.name == "contentTitle" })?.value
        )
        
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
        
        print("🔗 [DeepLinkService] Set destination: \(destination ?? .activityFeed)")
    }
    
    // MARK: - Destination Determination
    
    private func determineDestination(for deepLink: NotificationDeepLink) -> NavigationDestination? {
        print("🔗 [DeepLinkService] Determining destination for type: \(deepLink.type)")
        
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
            if let contentId = deepLink.data?.contentId {
                print("🔗 [DeepLinkService] Repost notification - navigating to original content")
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
                print("🔗 [DeepLinkService] Repost notification fallback - navigating to review")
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
        activeReview = nil
        activeDiscovery = nil
        activeComment = nil
        activeProfileID = nil
        shouldNavigate = false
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