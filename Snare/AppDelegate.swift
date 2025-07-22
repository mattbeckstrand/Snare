import UIKit
import UserNotifications

class AppDelegate: NSObject, UIApplicationDelegate {
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        
        print("🚀 [AppDelegate] Application did finish launching")
        
        // Set up push notification delegate
        UNUserNotificationCenter.current().delegate = PushNotificationService.shared
        print("🔔 [AppDelegate] Push notification delegate set")
        
        // Setup notification categories
        PushNotificationService.shared.setupNotificationCategories()
        
        // Check if app is registered for remote notifications
        let isRegistered = application.isRegisteredForRemoteNotifications
        print("🔔 [AppDelegate] App registered for remote notifications: \(isRegistered)")
        
        // Check current notification settings
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            print("🔔 [AppDelegate] Notification authorization status: \(settings.authorizationStatus.rawValue)")
            print("🔔 [AppDelegate] Alert setting: \(settings.alertSetting.rawValue)")
            print("🔔 [AppDelegate] Badge setting: \(settings.badgeSetting.rawValue)")
            print("🔔 [AppDelegate] Sound setting: \(settings.soundSetting.rawValue)")
        }
        
        return true
    }
    
    // MARK: - Push Notification Device Token Handling
    
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let tokenString = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        print("✅ [AppDelegate] Device Token received: \(tokenString)")
        
        // Send device token to backend
        Task {
            await sendDeviceTokenToBackend(tokenString)
        }
    }
    
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("❌ [AppDelegate] Failed to register for remote notifications: \(error.localizedDescription)")
        print("❌ [AppDelegate] Error details: \(error)")
    }
    
    private func sendDeviceTokenToBackend(_ token: String) async {
        print("🔔 [AppDelegate] Attempting to send device token to backend...")
        do {
            let session = try await SupabaseService.shared.client.auth.session
            let userId = session.user.id
            print("🔔 [AppDelegate] User ID for device token: \(userId.uuidString)")
            
            // Create device token data struct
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
            
            print("✅ Device token successfully sent to backend: \(token)")
        } catch {
            print("❌ Failed to send device token to backend: \(error.localizedDescription)")
            print("❌ Error details: \(error)")
        }
    }
}
    
