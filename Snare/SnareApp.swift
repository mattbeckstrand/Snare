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

    var body: some Scene {
        WindowGroup {
            RootView()
                .task {
                    // Perform an initial hard sync once the UI is up.
                    await runHardSyncIfNeeded(reason: "app_launch")
                }
                .onChange(of: scenePhase) { newPhase in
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

        print("🔄 [SnareApp] Performing hard sync triggered by \(reason)…")
        await ListeningHistoryService.shared.syncAllPlatforms()

        // Notify interested views/view-models that new data may be available.
        NotificationCenter.default.post(name: .refreshHomeFeed, object: nil)

        if reason == "app_launch" {
            didRunInitialSync = true
        }
    }
}
