import UIKit
import PostHog
import SwiftUI
import UserNotifications
import GoogleSignIn

class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Set up push notification delegate
        UNUserNotificationCenter.current().delegate = self
        // Register notification categories for actionable notifications
        PushNotificationService.shared.setupNotificationCategories()
        
        // Register for remote notifications
        application.registerForRemoteNotifications()
        
        // Only check current notification authorization status (no prompt here)
        DispatchQueue.main.async {
            PushNotificationService.shared.checkAuthorizationStatus()
        }
        
        // Initialize PostHog Analytics
        let POSTHOG_API_KEY = "phc_2aGWvdjVbms44HR9FVVSZZuGrqAbsVRu97vXIGyXmeJ"
        let POSTHOG_HOST = "https://us.i.posthog.com"
        let config = PostHogConfig(apiKey: POSTHOG_API_KEY, host: POSTHOG_HOST)
        PostHogSDK.shared.setup(config)
        
        // Optional: basic launch event
        PostHogSDK.shared.capture("app_open")
        
        // Configure Google Sign-In
        configureGoogleSignIn()
        
        return true
    }
    
    // MARK: - Google Sign-In Configuration
    
    private func configureGoogleSignIn() {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let plist = NSDictionary(contentsOfFile: path),
              let clientId = plist["CLIENT_ID"] as? String else {
            // Fallback to Info.plist configuration
            guard let clientId = getClientIdFromInfoPlist() else {
                print("[AppDelegate] Warning: No Google client ID found in GoogleService-Info.plist or Info.plist")
                return
            }
            guard let config = GIDConfiguration(clientID: clientId) else {
                print("[AppDelegate] Error: Failed to create GIDConfiguration")
                return
            }
            GIDSignIn.sharedInstance.configuration = config
            return
        }
        
        guard let config = GIDConfiguration(clientID: clientId) else {
            print("[AppDelegate] Error: Failed to create GIDConfiguration")
            return
        }
        
        GIDSignIn.sharedInstance.configuration = config
        print("[AppDelegate] Google Sign-In configured successfully")
    }
    
    /// Get client ID from Info.plist as fallback
    private func getClientIdFromInfoPlist() -> String? {
        // Extract client ID from URL scheme in Info.plist
        guard let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] else {
            return nil
        }
        
        for urlType in urlTypes {
            if let schemes = urlType["CFBundleURLSchemes"] as? [String] {
                for scheme in schemes {
                    if scheme.contains("googleusercontent.apps") {
                        // Extract client ID from reverse URL scheme
                        return scheme
                    }
                }
            }
        }
        return nil
    }
    
    // MARK: - URL Handling for OAuth Callbacks
    
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        // Handle Google Sign-In callbacks
        if GIDSignIn.sharedInstance.handle(url) {
            return true
        }
        
        // Handle other URL schemes (Spotify, Apple, etc.)
        return false
    }
    
    // MARK: - Push Notification Methods
    
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let tokenString = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        
        // Store the device token
        UserDefaults.standard.set(tokenString, forKey: "deviceToken")
        
        // Send token to server
        Task {
            await PushNotificationService.shared.registerDeviceToken(tokenString)
        }
    }
    
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Handle registration failure silently
    }
    
    // Handle notification when app is in background/closed
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        // Delegate to PushNotificationService for proper handling
        PushNotificationService.shared.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
    }
    
    // Handle notification when app is in foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Delegate to PushNotificationService for proper handling
        PushNotificationService.shared.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
    }
}
    
