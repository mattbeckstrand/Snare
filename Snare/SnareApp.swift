//
//  SnareApp.swift
//  Snare
//
//  Created by Matt Beckatrand on 7/1/25.
//

import SwiftUI

// MARK: - Application Entry

@main
struct SnareApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var didRunInitialSync = false
    @AppStorage("colorSchemePreference") private var colorSchemePreference: String = "system"
    
    // Connect AppDelegate for push notifications
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(resolveColorScheme())
                .task {
                    print("🚀 App startup task beginning...")
                    
                    // PHASE 1 OPTIMIZATION: Defer non-critical operations to background
                    // Only request push notifications in background to avoid blocking UI
                    Task.detached(priority: .background) {
                        print("🔔 Requesting push notification permissions in background...")
                        await requestPushNotificationPermissions()
                    }
                    
                    // PHASE 1 OPTIMIZATION: Defer heavy sync to background
                    // Don't block UI with hard sync on startup
                    Task.detached(priority: .background) {
                        print("🔄 Running background sync...")
                        await runBackgroundSyncIfNeeded(reason: "app_launch")
                    }
                    
                    print("✅ App startup task completed - UI ready immediately")
                }
                .onChange(of: scenePhase, initial: false) { oldPhase, newPhase in
                    switch newPhase {
                    case .active:
                        // PHASE 1 OPTIMIZATION: Only run lightweight sync when becoming active
                        Task.detached(priority: .background) { 
                            await runLightweightSyncIfNeeded(reason: "became_active") 
                        }
                    case .background:
                        Task { await refreshSessionBeforeBackground() }
                    default:
                        break
                    }
                }
        }
    }

    /// PHASE 1 OPTIMIZATION: Lightweight sync that doesn't block UI
    @MainActor
    private func runLightweightSyncIfNeeded(reason: String) async {
        guard MusicServiceManager.shared.hasAnyConnection else { return }

        // Only run once for the initial launch
        if reason == "app_launch" && didRunInitialSync {
            return
        }

        // Use lightweight sync instead of full sync
        await SyncManager.shared.quickSync()

        if reason == "app_launch" {
            didRunInitialSync = true
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Background sync for heavy operations
    private func runBackgroundSyncIfNeeded(reason: String) async {
        guard MusicServiceManager.shared.hasAnyConnection else { return }

        // Only run once for the initial launch
        if reason == "app_launch" && didRunInitialSync {
            return
        }

        // Run full sync in background with lower priority
        await ListeningHistoryService.shared.syncAllPlatforms()

        if reason == "app_launch" {
            didRunInitialSync = true
        }
    }

    private func resolveColorScheme() -> ColorScheme? {
        switch colorSchemePreference {
        case "light": return .light
        case "dark": return .dark
        default: return nil // system
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Request push notification permissions in background
    private func requestPushNotificationPermissions() async {
        do {
            let granted = await PushNotificationService.shared.requestAuthorization()
            if granted {
                print("✅ Push notification permissions granted")
            } else {
                print("❌ Push notification permissions denied")
            }
        }
    }
    
    /// Proactively refresh session before app goes to background to prevent token expiration
    @MainActor
    private func refreshSessionBeforeBackground() async {
        print("🔄 [App] Checking if session needs refresh before backgrounding...")
        
        guard let session = AuthService.shared.getCurrentSession() else { return }
        
        // Check if token will expire in the next 10 minutes
        let tenMinutesFromNow = Date().addingTimeInterval(600)
        let expirationDate = Date(timeIntervalSince1970: TimeInterval(session.expiresAt))
        
        if expirationDate < tenMinutesFromNow {
            print("🔄 [App] Token expires soon, refreshing proactively...")
            await AuthService.shared.restoreSession()
        }
    }
}
