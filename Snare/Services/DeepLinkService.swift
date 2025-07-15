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
            followerName: nil
        )
        
        self.data = data
    }
}

// MARK: - Navigation Destination
enum NavigationDestination: Identifiable {
    case reviewDetail(reviewId: String)
    case userProfile(userId: String)
    case comments(reviewId: String, targetCommentId: UUID? = nil)
    case songDetail(songId: String)
    case albumDetail(albumId: String)
    case artistDetail(artistName: String)
    case activityFeed
    case messages
    
    var id: String {
        switch self {
        case .reviewDetail(let reviewId): return "review-\(reviewId)"
        case .userProfile(let userId): return "profile-\(userId)"
        case .comments(let reviewId, let targetCommentId): 
            if let commentId = targetCommentId {
                return "comments-\(reviewId)-\(commentId)"
            } else {
                return "comments-\(reviewId)"
            }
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
    
    @Published var pendingDestination: NavigationDestination?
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
            print("❌ [DeepLinkService] Failed to parse notification deep link: \(url)")
            return
        }
        
        print("🔗 [DeepLinkService] Parsed deep link: \(deepLink)")
        print("🔗 [DeepLinkService] Notification type: \(deepLink.type)")
        print("🔗 [DeepLinkService] Review ID: \(deepLink.data?.reviewId ?? "nil")")
        print("🔗 [DeepLinkService] Comment ID: \(deepLink.data?.commentId?.uuidString ?? "nil")")
        print("🔗 [DeepLinkService] Follower ID: \(deepLink.data?.followerId?.uuidString ?? "nil")")
        
        // Mark notification as read
        Task {
            await NotificationService.shared.markAsRead(deepLink.notificationId)
        }
        
        // Determine navigation destination
        let destination = determineDestination(for: deepLink)
        
        print("🔗 [DeepLinkService] Determined destination: \(destination)")
        
        // Set navigation state
        pendingDestination = destination
        shouldNavigate = true
        
        print("🔗 [DeepLinkService] Set destination: \(destination)")
    }
    
    // MARK: - Destination Determination
    
    private func determineDestination(for deepLink: NotificationDeepLink) -> NavigationDestination {
        switch deepLink.type {
        case .like:
            // Check if this is a comment like or review like
            if let commentId = deepLink.data?.commentId, let reviewId = deepLink.data?.reviewId {
                // This is a comment like - navigate to comments with the specific comment highlighted
                return .comments(reviewId: reviewId, targetCommentId: commentId)
            } else if let reviewId = deepLink.data?.reviewId {
                // This is a review like - navigate to the review in SimpleReviewFeed
                return .reviewDetail(reviewId: reviewId)
            }
            
        case .comment:
            if let reviewId = deepLink.data?.reviewId {
                // Check if this is a reply to a comment
                if let commentId = deepLink.data?.commentId {
                    // This is a reply to a specific comment - navigate to comments with that comment highlighted
                    return .comments(reviewId: reviewId, targetCommentId: commentId)
                } else {
                    // This is a new comment on a review - navigate to comments
                    return .comments(reviewId: reviewId)
                }
            }
            
        case .follow:
            if let followerId = deepLink.data?.followerId {
                return .userProfile(userId: followerId.uuidString)
            }
            
        case .message:
            return .messages
            
        case .listeningActivity:
            return .activityFeed
        }
        
        // Fallback
        return .activityFeed
    }
    
    // MARK: - Navigation Control
    
    func clearPendingNavigation() {
        pendingDestination = nil
        shouldNavigate = false
    }
    
    func navigateToNotification(_ notification: UserNotification) {
        let deepLink = NotificationDeepLink(notification: notification)
        let url = deepLink.url
        handleURL(url)
    }
    
    // MARK: - Testing Utilities
    
    /// Test method to simulate a notification deep link
    func testNotificationDeepLink(type: NotificationType, reviewId: String? = nil, commentId: String? = nil, followerId: String? = nil) {
        let testNotification = UserNotification(
            id: UUID(),
            userId: UUID(),
            type: type,
            title: "Test Notification",
            message: "This is a test notification",
            data: NotificationData(
                reviewId: reviewId,
                commentId: commentId != nil ? UUID(uuidString: commentId!) : nil,
                followerId: followerId != nil ? UUID(uuidString: followerId!) : nil
            ),
            isRead: false,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(86400)
        )
        
        navigateToNotification(testNotification)
    }
    
    /// Generate a test URL for a notification
    func generateTestURL(type: NotificationType, reviewId: String? = nil, commentId: String? = nil, followerId: String? = nil) -> URL {
        let testNotification = UserNotification(
            id: UUID(),
            userId: UUID(),
            type: type,
            title: "Test",
            message: "Test",
            data: NotificationData(
                reviewId: reviewId,
                commentId: commentId != nil ? UUID(uuidString: commentId!) : nil,
                followerId: followerId != nil ? UUID(uuidString: followerId!) : nil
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