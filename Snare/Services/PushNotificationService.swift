import Foundation
import UserNotifications
import SwiftUI

class PushNotificationService: NSObject, ObservableObject {
    static let shared = PushNotificationService()
    
    @Published var isAuthorized = false
    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var isLoading = false
    @Published var error: String?
    
    @Published var deviceToken: String?
    
    let notificationCenter = UNUserNotificationCenter.current()
    private let deepLinkService = DeepLinkService.shared
    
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
                // Consider both authorized and provisional as authorized
                self.isAuthorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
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
            print("❌ [PushNotificationService] Authorization error: \(error.localizedDescription)")
            await MainActor.run {
                self.error = "Failed to request notification permissions: \(error.localizedDescription)"
                self.isLoading = false
            }
            return false
        }
    }
    
    /// Request authorization again (useful if user denied initially)
    func requestAuthorizationAgain() async -> Bool {
        // If currently denied, we need to direct user to settings
        if authorizationStatus == .denied {
            await MainActor.run {
                openNotificationSettings()
            }
            return false
        }
        
        // Otherwise, try requesting again
        return await requestAuthorization()
    }
    
    /// Request full authorization (not provisional)
    func requestFullAuthorization() async -> Bool {
        await MainActor.run { self.isLoading = true; self.error = nil }
        
        do {
            let granted = try await notificationCenter.requestAuthorization(
                options: [.alert, .badge, .sound] // Remove .provisional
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
            print("❌ [PushNotificationService] Full authorization error: \(error.localizedDescription)")
            await MainActor.run {
                self.error = "Failed to request full notification permissions: \(error.localizedDescription)"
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
                print("❌ [PushNotificationService] Failed to schedule notification: \(error.localizedDescription)")
            } else {
                print("✅ [PushNotificationService] Local notification scheduled successfully")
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
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }
    
    /// Get detailed notification settings for debugging
    func getDetailedNotificationSettings() async -> String {
        let settings = await notificationCenter.notificationSettings()
        return """
        Authorization Status: \(settings.authorizationStatus.rawValue)
        Alert Setting: \(settings.alertSetting.rawValue)
        Badge Setting: \(settings.badgeSetting.rawValue)
        Sound Setting: \(settings.soundSetting.rawValue)
        Notification Center Setting: \(settings.notificationCenterSetting.rawValue)
        Lock Screen Setting: \(settings.lockScreenSetting.rawValue)
        """
    }
    
    // MARK: - Testing
    
    /// Get current notification status description
    func getNotificationStatusDescription() -> String {
        switch authorizationStatus {
        case .notDetermined:
            return "Notifications not yet requested"
        case .denied:
            return "Notifications denied - enable in Settings"
        case .authorized:
            return "Notifications enabled"
        case .provisional:
            return "Provisional notifications enabled"
        case .ephemeral:
            return "Ephemeral notifications enabled"
        @unknown default:
            return "Unknown status"
        }
    }
    
    /// Send a test notification (for debugging)
    func sendTestNotification() {
        print("🔔 [PushNotificationService] Sending test notification...")
        
        // First check if we're authorized
        notificationCenter.getNotificationSettings { settings in
            print("🔔 [PushNotificationService] Test notification - Authorization status: \(settings.authorizationStatus.rawValue)")
            
            // Get app state on main thread to avoid threading issues
            DispatchQueue.main.async {
                let appState = UIApplication.shared.applicationState.rawValue
                print("🔔 [PushNotificationService] Current app state: \(appState)")
            }
            
            if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
                // Send immediate notification
                self.scheduleLocalNotification(
                    title: "Test Notification",
                    body: "This is a test notification from Snare",
                    category: "DEFAULT",
                    userInfo: ["type": "test"],
                    timeInterval: 1
                )
                print("🔔 [PushNotificationService] Test notification scheduled")
                
                // Also schedule a delayed notification to test background delivery
                self.scheduleLocalNotification(
                    title: "Delayed Test",
                    body: "This notification was scheduled 5 seconds ago",
                    category: "DEFAULT",
                    userInfo: ["type": "delayed_test"],
                    timeInterval: 5
                )
                print("🔔 [PushNotificationService] Delayed test notification scheduled")
                
                // If provisional, suggest requesting full authorization
                if settings.authorizationStatus == .provisional {
                    print("🔔 [PushNotificationService] Provisional authorization detected - notifications may have limitations")
                    
                    // Try a different approach for provisional notifications
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        self.scheduleLocalNotification(
                            title: "Provisional Test",
                            body: "This is a provisional notification test",
                            category: "DEFAULT",
                            userInfo: ["type": "provisional_test"],
                            timeInterval: 0
                        )
                        print("🔔 [PushNotificationService] Provisional test notification scheduled")
                    }
                }
            } else if settings.authorizationStatus == .denied {
                print("❌ [PushNotificationService] Notifications denied by user - need to open settings")
                // Open settings to allow user to enable notifications
                DispatchQueue.main.async {
                    self.openNotificationSettings()
                }
            } else {
                print("❌ [PushNotificationService] Not authorized for notifications - status: \(settings.authorizationStatus.rawValue)")
            }
        }
    }
    
    // MARK: - Error Handling
    
    func clearError() {
        error = nil
    }
    
    // MARK: - Token Registration
    
    func registerDeviceTokenIfNeeded() async {
        guard let token = deviceToken else {
            print("🔔 [PushNotificationService] No device token to register.")
            return
        }
        
        print("🔔 [PushNotificationService] Attempting to register stored device token...")
        do {
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id
            
            struct DeviceTokenData: Codable {
                let user_id: String
                let device_token: String
                let is_active: Bool
                let created_at: String
            }
            
            let deviceTokenData = DeviceTokenData(
                user_id: userId.uuidString,
                device_token: token,
                is_active: true,
                created_at: ISO8601DateFormatter().string(from: Date())
            )
            
            try await SupabaseService.shared.client
                .from("user_device_tokens")
                .upsert(deviceTokenData, onConflict: "user_id,device_token")
                .execute()
            
            print("✅ [PushNotificationService] Device token successfully sent to backend: \(token)")
            
            // Clear the token so we don't re-register it unnecessarily
            await MainActor.run {
                self.deviceToken = nil
            }
            
        } catch {
            print("❌ [PushNotificationService] Failed to send device token to backend: \(error.localizedDescription)")
            print("❌ [PushNotificationService] Error details: \(error)")
        }
    }
    
    /// Check current device token registration status
    func checkDeviceTokenRegistration() async {
        do {
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id.uuidString
            
            // Check what's in the database for this user
            let tokens: [DeviceTokenRecord] = try await SupabaseService.shared.client
                .from("user_device_tokens")
                .select("user_id, device_token, is_active, created_at")
                .eq("user_id", value: userId)
                .execute()
                .value
            
            print("🔍 [PushNotificationService] Found \(tokens.count) device tokens for user \(userId)")
            
        } catch {
            print("❌ [PushNotificationService] Failed to check device token registration: \(error)")
        }
    }
    
    // Helper struct for device token records
    private struct DeviceTokenRecord: Codable {
        let userId: String
        let deviceToken: String
        let isActive: Bool
        let createdAt: String
        
        enum CodingKeys: String, CodingKey {
            case userId = "user_id"
            case deviceToken = "device_token"
            case isActive = "is_active"
            case createdAt = "created_at"
        }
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
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .sound, .badge])
        } else {
            completionHandler([.alert, .sound, .badge])
        }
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
        print("🔔 [PushNotificationService] Handling default notification tap")
        print("🔔 [PushNotificationService] User info: \(userInfo)")
        
        // Create deep link for default notification tap
        createDeepLinkFromUserInfo(userInfo)
    }
    
    // MARK: - Deep Link Creation
    
    private func createDeepLinkFromUserInfo(_ userInfo: [String: Any]) {
        print("🔗 [PushNotificationService] Creating deep link from user info: \(userInfo)")
        
        guard let notificationId = userInfo["notification_id"] as? String,
              let type = userInfo["type"] as? String,
              let target = userInfo["target"] as? String else {
            print("❌ [PushNotificationService] Invalid userInfo for deep link creation")
            print("❌ [PushNotificationService] Missing required fields: notification_id, type, or target")
            return
        }
        
        print("🔗 [PushNotificationService] Valid notification data - ID: \(notificationId), Type: \(type), Target: \(target)")
        
        // Create simplified deep link
        var navigationData: [String: String] = [:]
        for (key, value) in userInfo {
            if key != "notification_id" && key != "type" && key != "target" {
                navigationData[key] = String(describing: value)
            }
        }
        
        print("🔗 [PushNotificationService] Navigation data: \(navigationData)")
        
        // Create a simple URL for navigation
        var components = URLComponents()
        components.scheme = "snare"
        components.host = "notification"
        components.path = "/\(notificationId)"
        components.queryItems = [
            URLQueryItem(name: "target", value: target)
        ]
        
        // Add navigation data as query parameters
        for (key, value) in navigationData {
            components.queryItems?.append(URLQueryItem(name: key, value: value))
        }
        
        // Navigate using the simplified system
        DispatchQueue.main.async {
            if let url = components.url {
                print("🔗 [PushNotificationService] Navigating to URL: \(url)")
                self.deepLinkService.handleURL(url)
            } else {
                print("❌ [PushNotificationService] Failed to create URL from components")
            }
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
    
    // MARK: - Direct Edge Function Calls
    
    /// Send push notification directly to edge function (bypasses database function)
    func sendPushNotificationDirectly(
        userId: String,
        title: String,
        body: String,
        type: String = "default",
        data: [String: Any] = [:],
        badge: Int = 1
    ) async throws {
        print("🔔 [PushNotificationService] Sending push notification directly to edge function...")
        
        let payload: [String: Any] = [
            "userId": userId,
            "title": title,
            "body": body,
            "type": type,
            "data": data,
            "badge": badge
        ]
        
        let url = URL(string: "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/send-push-notification")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Get the current session token
        let session = try await SupabaseService.shared.client.auth.session
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        // Note: apikey header is optional for edge functions with JWT auth
        
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        if let httpResponse = response as? HTTPURLResponse {
            print("🔔 [PushNotificationService] Edge function response: \(httpResponse.statusCode)")
            if let responseString = String(data: data, encoding: .utf8) {
                print("🔔 [PushNotificationService] Response: \(responseString)")
            }
            
            if httpResponse.statusCode == 200 {
                print("✅ [PushNotificationService] Push notification sent successfully")
            } else {
                print("❌ [PushNotificationService] Push notification failed with status: \(httpResponse.statusCode)")
            }
        }
    }
    
    /// Test the edge function directly
    func testEdgeFunction() async {
        print("🧪 [PushNotificationService] Testing edge function directly...")
        
        do {
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id.uuidString
            
            try await sendPushNotificationDirectly(
                userId: userId,
                title: "🧪 Edge Function Test",
                body: "Testing direct edge function call from iOS app",
                type: "test",
                data: ["test": "direct_call", "timestamp": Date().timeIntervalSince1970],
                badge: 1
            )
        } catch {
            print("❌ [PushNotificationService] Edge function test failed: \(error)")
        }
    }
    
    /// Test push notification to current user
    func testPushNotificationToCurrentUser() async {
        print("🧪 [PushNotificationService] Testing push notification to current user...")
        
        do {
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id.uuidString
            
            print("🧪 [PushNotificationService] Current user ID: \(userId)")
            
            try await SupabaseService.shared.sendPushNotification(
                userId: userId,
                title: "🧪 Test Notification",
                body: "This is a test notification to verify push notifications are working!",
                type: "test",
                data: ["source": "ios_test", "timestamp": Date().timeIntervalSince1970],
                badge: 1
            )
            
            print("✅ [PushNotificationService] Test notification sent successfully")
        } catch {
            print("❌ [PushNotificationService] Test notification failed: \(error)")
        }
    }
} 