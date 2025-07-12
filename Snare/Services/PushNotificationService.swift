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
        // TODO: Implement like action
        print("Like action triggered with userInfo: \(userInfo)")
    }
    
    private func handleReplyAction(userInfo: [String: Any], reply: String) {
        // TODO: Implement reply action
        print("Reply action triggered with reply: \(reply), userInfo: \(userInfo)")
    }
    
    private func handleFollowAction(userInfo: [String: Any]) {
        // TODO: Implement follow action
        print("Follow action triggered with userInfo: \(userInfo)")
    }
    
    private func handleMessageAction(userInfo: [String: Any], message: String) {
        // TODO: Implement message action
        print("Message action triggered with message: \(message), userInfo: \(userInfo)")
    }
    
    private func handleDefaultAction(userInfo: [String: Any]) {
        // TODO: Implement default tap action
        print("Default action triggered with userInfo: \(userInfo)")
    }
} 