import UIKit
import UserNotifications
import Supabase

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
        print("✅ [AppDelegate] Device Token received and stored: \(tokenString)")
        
        // Store the device token in the PushNotificationService
        PushNotificationService.shared.deviceToken = tokenString
        
        // Attempt to register the token immediately in case the user is already logged in
        Task {
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
        }
    }
    
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("❌ [AppDelegate] Failed to register for remote notifications: \(error.localizedDescription)")
        print("❌ [AppDelegate] Error details: \(error)")
    }
}
    
