import Foundation
import UserNotifications
import SwiftUI

class PushNotificationService: NSObject, ObservableObject {
    static let shared = PushNotificationService()
    
    @Published var isAuthorized = false
    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var isLoading = false
    @Published var error: String?
    
    private let notificationCenter = UNUserNotificationCenter.current()
    
    private override init() {
        super.init()
        checkAuthorizationStatus()
    }
    
    // MARK: - Authorization
    
    /// Check current authorization status
    func checkAuthorizationStatus() {
        notificationCenter.getNotificationSettings { [weak self] settings in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.authorizationStatus = settings.authorizationStatus
                self.isAuthorized = settings.authorizationStatus == .authorized
            }
        }
    }
    
    /// Request push notification permissions
    func requestAuthorization() async -> Bool {
        await MainActor.run { self.isLoading = true; self.error = nil }
        
        do {
            let granted = try await notificationCenter.requestAuthorization(
                options: [.alert, .badge, .sound, .provisional]
            )
            
            await MainActor.run {
                self.isAuthorized = granted
                self.isLoading = false
                self.checkAuthorizationStatus()
            }
            
            if granted {
                await registerForRemoteNotifications()
            }
            
            return granted
        } catch {
            await MainActor.run {
                self.error = "Failed to request notification permissions: \(error.localizedDescription)"
                self.isLoading = false
            }
            return false
        }
    }
    
    /// Register for remote notifications
    private func registerForRemoteNotifications() async {
        await MainActor.run {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }
    
    /// Unregister from remote notifications
    func unregisterFromRemoteNotifications() {
        DispatchQueue.main.async {
            UIApplication.shared.unregisterForRemoteNotifications()
        }
    }
    
    // MARK: - Notification Categories and Actions
    
    /// Setup notification categories with custom actions
    func setupNotificationCategories() {
        // Like notification category
        let likeAction = UNNotificationAction(
            identifier: "LIKE_ACTION",
            title: "Like Back",
            options: [.foreground]
        )
        let likeCategory = UNNotificationCategory(
            identifier: "LIKE_CATEGORY",
            actions: [likeAction],
            intentIdentifiers: [],
            options: []
        )
        
        // Comment notification category
        let replyAction = UNTextInputNotificationAction(
            identifier: "REPLY_ACTION",
            title: "Reply",
            options: [.foreground],
            textInputButtonTitle: "Send",
            textInputPlaceholder: "Write a reply..."
        )
        let commentCategory = UNNotificationCategory(
            identifier: "COMMENT_CATEGORY",
            actions: [replyAction],
            intentIdentifiers: [],
            options: []
        )
        
        // Follow notification category
        let followAction = UNNotificationAction(
            identifier: "FOLLOW_ACTION",
            title: "Follow Back",
            options: [.foreground]
        )
        let followCategory = UNNotificationCategory(
            identifier: "FOLLOW_CATEGORY",
            actions: [followAction],
            intentIdentifiers: [],
            options: []
        )
        
        // Message notification category
        let messageAction = UNTextInputNotificationAction(
            identifier: "MESSAGE_ACTION",
            title: "Reply",
            options: [.foreground],
            textInputButtonTitle: "Send",
            textInputPlaceholder: "Write a message..."
        )
        let messageCategory = UNNotificationCategory(
            identifier: "MESSAGE_CATEGORY",
            actions: [messageAction],
            intentIdentifiers: [],
            options: []
        )
        
        // Register all categories
        notificationCenter.setNotificationCategories([
            likeCategory,
            commentCategory,
            followCategory,
            messageCategory
        ])
    }
    
    // MARK: - Local Notifications
    
    /// Schedule a local notification
    func scheduleLocalNotification(
        title: String,
        body: String,
        category: String = "DEFAULT",
        userInfo: [String: Any] = [:],
        timeInterval: TimeInterval = 0
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.userInfo = userInfo
        content.sound = .default
        
        let trigger = timeInterval > 0 ? 
            UNTimeIntervalNotificationTrigger(timeInterval: timeInterval, repeats: false) : nil
        
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: trigger
        )
        
        notificationCenter.add(request) { error in
            if let error = error {
                print("Failed to schedule notification: \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Badge Management
    
    /// Set app badge count
    func setBadgeCount(_ count: Int) {
        UIApplication.shared.applicationIconBadgeNumber = count
    }
    
    /// Clear app badge
    func clearBadge() {
        UIApplication.shared.applicationIconBadgeNumber = 0
    }
    
    // MARK: - Settings Management
    
    /// Open notification settings in iOS Settings app
    func openNotificationSettings() {
        if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(settingsUrl)
        }
    }
    
    /// Check if notifications are enabled in system settings
    func areNotificationsEnabled() async -> Bool {
        let settings = await notificationCenter.notificationSettings()
        return settings.authorizationStatus == .authorized
    }
    
    // MARK: - Testing
    
    /// Send a test notification (for debugging)
    func sendTestNotification() {
        scheduleLocalNotification(
            title: "Test Notification",
            body: "This is a test notification from Snare",
            category: "DEFAULT",
            userInfo: ["type": "test"],
            timeInterval: 1
        )
    }
    
    // MARK: - Error Handling
    
    func clearError() {
        error = nil
    }
}

// MARK: - Notification Delegate Extension

extension PushNotificationService: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show notification even when app is in foreground
        completionHandler([.banner, .sound, .badge])
    }
    
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfoAny = response.notification.request.content.userInfo
        let userInfo = userInfoAny as? [String: Any] ?? [:]
        
        // Handle notification actions
        switch response.actionIdentifier {
        case "LIKE_ACTION":
            handleLikeAction(userInfo: userInfo)
        case "REPLY_ACTION":
            if let textResponse = response as? UNTextInputNotificationResponse {
                handleReplyAction(userInfo: userInfo, reply: textResponse.userText)
            }
        case "FOLLOW_ACTION":
            handleFollowAction(userInfo: userInfo)
        case "MESSAGE_ACTION":
            if let textResponse = response as? UNTextInputNotificationResponse {
                handleMessageAction(userInfo: userInfo, message: textResponse.userText)
            }
        default:
            // Handle default tap action
            handleDefaultAction(userInfo: userInfo)
        }
        
        completionHandler()
    }
    
    // MARK: - Action Handlers
    
    private func handleLikeAction(userInfo: [String: Any]) {
        // Create deep link for like notification
        createDeepLinkFromUserInfo(userInfo)
    }
    
    private func handleReplyAction(userInfo: [String: Any], reply: String) {
        // First create the reply
        Task {
            await handleReplyCreation(userInfo: userInfo, reply: reply)
        }
        // Then create deep link to the comment thread
        createDeepLinkFromUserInfo(userInfo)
    }
    
    private func handleFollowAction(userInfo: [String: Any]) {
        // Create deep link for follow notification
        createDeepLinkFromUserInfo(userInfo)
    }
    
    private func handleMessageAction(userInfo: [String: Any], message: String) {
        // Handle message creation and then deep link
        Task {
            await handleMessageCreation(userInfo: userInfo, message: message)
        }
        createDeepLinkFromUserInfo(userInfo)
    }
    
    private func handleDefaultAction(userInfo: [String: Any]) {
        // Create deep link for default tap action
        createDeepLinkFromUserInfo(userInfo)
    }
    
    // MARK: - Deep Link Creation
    
    private func createDeepLinkFromUserInfo(_ userInfo: [String: Any]) {
        guard let notificationId = userInfo["notification_id"] as? String,
              let typeString = userInfo["type"] as? String,
              let type = NotificationType(rawValue: typeString) else {
            print("❌ [PushNotificationService] Invalid userInfo for deep link creation")
            return
        }
        
        // Create notification data using the proper initializer
        let notificationData = NotificationData(
            reviewId: userInfo["review_id"] as? String,
            commentId: (userInfo["comment_id"] as? String).flatMap { UUID(uuidString: $0) },
            likerId: (userInfo["liker_id"] as? String).flatMap { UUID(uuidString: $0) },
            likerName: userInfo["liker_name"] as? String,
            commenterId: (userInfo["commenter_id"] as? String).flatMap { UUID(uuidString: $0) },
            commenterName: userInfo["commenter_name"] as? String,
            reviewTitle: userInfo["review_title"] as? String,
            reviewType: userInfo["review_type"] as? String,
            commentContent: userInfo["comment_content"] as? String,
            followerId: (userInfo["follower_id"] as? String).flatMap { UUID(uuidString: $0) },
            followerName: userInfo["follower_name"] as? String
        )
        
        // Create notification object
        let notification = UserNotification(
            id: UUID(uuidString: notificationId) ?? UUID(),
            userId: UUID(), // This will be set by the service
            type: type,
            title: userInfo["title"] as? String ?? "Notification",
            message: userInfo["message"] as? String ?? "",
            data: notificationData,
            isRead: false,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(86400)
        )
        
        // Use DeepLinkService to handle navigation on main actor
        DispatchQueue.main.async {
            DeepLinkService.shared.navigateToNotification(notification)
        }
    }
    
    // MARK: - Action Implementation
    
    private func handleReplyCreation(userInfo: [String: Any], reply: String) async {
        guard let reviewId = userInfo["reviewId"] as? String,
              let commentIdString = userInfo["commentId"] as? String,
              let commentId = UUID(uuidString: commentIdString) else {
            print("❌ [PushNotificationService] Missing data for reply creation")
            return
        }
        
        do {
            // Create reply to the comment
            _ = try await ReviewCommentService.shared.addComment(
                reviewId: reviewId,
                content: reply,
                parentId: commentId
            )
            print("✅ [PushNotificationService] Reply created successfully")
        } catch {
            print("❌ [PushNotificationService] Failed to create reply: \(error)")
        }
    }
    
    private func handleMessageCreation(userInfo: [String: Any], message: String) async {
        // TODO: Implement message creation when messaging is available
        print("📝 [PushNotificationService] Message creation not implemented yet")
    }
} 