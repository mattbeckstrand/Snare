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

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(resolveColorScheme())
                .task {
                    // Perform an initial hard sync once the UI is up.
                    await runHardSyncIfNeeded(reason: "app_launch")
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
}
