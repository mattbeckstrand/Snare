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
                    
                    // Request push notification permissions
                    print("🔔 Requesting push notification permissions...")
                    await requestPushNotificationPermissions()
                    
                    // Perform an initial hard sync once the UI is up.
                    print("🔄 Running hard sync...")
                    await runHardSyncIfNeeded(reason: "app_launch")
                    
                    print("✅ App startup task completed")
                }
                .onChange(of: scenePhase, initial: false) { oldPhase, newPhase in
                    if newPhase == .active {
                        Task { await runHardSyncIfNeeded(reason: "became_active") }
                    }
                }
        }
    }

    /// Runs a full platform sync, bypassing the SyncManager's 60-second guard,
    /// while still relying on ListeningHistoryService's deduplication to avoid
    /// double-counting plays.
    @MainActor
    private func runHardSyncIfNeeded(reason: String) async {
        guard MusicServiceManager.shared.hasAnyConnection else { return }

        // Ensure we only run once for the initial launch; subsequent foreground
        // activations should still trigger.
        if reason == "app_launch" && didRunInitialSync {
            return
        }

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
    
    /// Request push notification permissions on app startup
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
}
