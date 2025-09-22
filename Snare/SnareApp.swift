//
//  SnareApp.swift
//  Snare
//
//  Created by Matt Beckatrand on 7/1/25.
//

import SwiftUI
import Supabase
import MusicKit
import UserNotifications
import Kingfisher

@main
struct SnareApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var authViewModel = AuthViewModel()
    @AppStorage("colorSchemePreference") private var colorSchemePreference = "dark"
    
    // Deep link state
    @State private var pendingDeepLinkNavigation: String?
    
    // Computed property to convert string preference to ColorScheme
    private var colorScheme: ColorScheme? {
        switch colorSchemePreference {
        case "light":
            return .light
        case "dark":
            return .dark
        case "system":
            return .dark
        default:
            return .dark
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ZStack {
                AppColors.background.ignoresSafeArea()
                RootView()
                    .background(Color.clear)
            }
                .environmentObject(authViewModel)
                .environmentObject(NotificationService.shared)
                .environmentObject(StartupPerformanceManager.shared)
                .preferredColorScheme(colorScheme)
                .onAppear {
                    // Migrate any legacy "system" preference to "dark" to default to dark mode
                    if colorSchemePreference == "system" {
                        colorSchemePreference = "dark"
                        print("[Theme] Migrated colorSchemePreference from 'system' to 'dark'")
                    }
                    ImageCacheTuner.shared.configure()
                    // Start optimized startup off the main thread
                    Task { @MainActor in
                        StartupPerformanceManager.shared.startOptimizedStartup()
                    }
                    // One-time cache legacy cleanup and weekly index prune off main thread
                    Task.detached(priority: .background) {
                        let didCleanupKey = "cache_did_cleanup_v1"
                        if UserDefaults.standard.bool(forKey: didCleanupKey) == false {
                            CacheService.shared.cleanupLegacyKeys()
                            UserDefaults.standard.set(true, forKey: didCleanupKey)
                        }
                        CacheService.shared.pruneIndexIfNeeded()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    // Handle any pending deep link navigation
                    if let deepLink = pendingDeepLinkNavigation {
                        // For now, just clear the pending navigation
                        // In a production app, you would handle the deep link properly
                        pendingDeepLinkNavigation = nil
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                    // Stop notification subscription when app goes to background
                    NotificationService.shared.unsubscribeFromNotifications()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                    // Stop notification subscription when app terminates
                    NotificationService.shared.unsubscribeFromNotifications()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                    // Check if session needs refresh before backgrounding
                    Task {
                        await checkAndRefreshSessionIfNeeded()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    // Purge in-memory cache immediately on memory pressure
                    CacheService.shared.clearMemory()
                }
                .task {
                    // Request notification permissions on app launch
                    await requestNotificationPermissions()
                }
        }
    }
    
    private func requestNotificationPermissions() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        
        switch settings.authorizationStatus {
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
                if granted {
                    // Permissions granted
                } else {
                    // Permissions denied
                }
            } catch {
                // Handle error
            }
        case .denied, .ephemeral, .provisional:
            // Handle different authorization states
            break
        case .authorized:
            // Already authorized
            break
        @unknown default:
            break
        }
    }
    
    private func checkAndRefreshSessionIfNeeded() async {
        // Check if current session expires soon and refresh if needed
        if let session = AuthService.shared.session {
            // For now, just refresh the session proactively
            // In a production app, you would check the actual expiration time
            do {
                try await AuthService.shared.refreshSession()
            } catch {
                // Handle refresh error silently
            }
        }
    }
}
