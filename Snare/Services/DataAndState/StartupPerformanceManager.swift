import Foundation
import SwiftUI

/// PHASE 1 OPTIMIZATION: Centralized startup performance management
class StartupPerformanceManager: ObservableObject {
    static let shared = StartupPerformanceManager()
    
    @Published var isStartupComplete = false
    @Published var startupPhase: StartupPhase = .initializing
    @Published var startupProgress: Double = 0.0
    
    private var startupTask: Task<Void, Never>?
    private var backgroundTasks: [Task<Void, Never>] = []
    
    enum StartupPhase: String, CaseIterable {
        case initializing = "Initializing"
        case authCheck = "Checking Authentication"
        case criticalData = "Loading Critical Data"
        case enhancementData = "Loading Enhancement Data"
        case backgroundSync = "Background Sync"
        case complete = "Complete"
        
        var progress: Double {
            switch self {
            case .initializing: return 0.0
            case .authCheck: return 0.2
            case .criticalData: return 0.5
            case .enhancementData: return 0.7
            case .backgroundSync: return 0.9
            case .complete: return 1.0
            }
        }
    }
    
    private init() {}
    
    /// PHASE 1 OPTIMIZATION: Start optimized startup sequence
    func startOptimizedStartup() {
        guard startupTask == nil else { return }
        
        startupTask = Task {
            await performOptimizedStartup()
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Perform startup with progressive loading
    private func performOptimizedStartup() async {
        let startTime = Date()
        
        // Phase 1: Auth check (fast, non-blocking)
        await updatePhase(.authCheck)
        await performAuthCheck()
        
        // Phase 2: Critical data loading (essential for UI)
        await updatePhase(.criticalData)
        await loadCriticalData()
        
        // Phase 3: Complete startup - let Discovery page load first
        await updatePhase(.complete)
        await MainActor.run {
            self.isStartupComplete = true
        }
        
        // PHASE 1 OPTIMIZATION: Start aggressive preloading after Discovery page loads
        startAggressivePreloading()
        
        let _ = Date().timeIntervalSince(startTime)
    }
    
    /// PHASE 1 OPTIMIZATION: Start aggressive preloading after Discovery page loads
    private func startAggressivePreloading() {
        let preloadTask = Task.detached(priority: .background) {
            
            // Don't preload user-specific data if not authenticated
            let hasSession = await MainActor.run {
                AuthService.shared.session != nil
            }
            guard hasSession else {
                return
            }
            
            // Preload non-Home tab data in parallel.
            // Home-related calls (getFollowingActivity, getFollowingUsers,
            // getRecentlyPlayed, quickUpdateIndicators) removed — HomeView.onAppear
            // already handles these, and calling them here just duplicated work.
            // Throwaway FollowingMusicViewModel also removed.
            await withTaskGroup(of: Void.self) { group in
                // Shared data (profile, following, popular users)
                group.addTask {
                    await SharedDataManager.shared.preloadAllData()
                }

                // Friends list and activity
                group.addTask {
                    await FriendsViewModel.shared.refreshAll(forceRefresh: false)
                }

                // Enhancement data for Discovery
                group.addTask {
                    await DiscoverViewModel.shared.loadEnhancementContentInBackground()
                }

                // Background sync
                group.addTask {
                    if await SyncManager.shared.needsSync {
                        await SyncManager.shared.quickSync()
                    }
                }
            }
            
        }
        
        backgroundTasks.append(preloadTask)
    }
    
    // preloadProfileAvatars removed — was already a no-op (Kingfisher handles caching).
    
    // loadEnhancementDataInBackground removed — was dead code (never called in
    // performOptimizedStartup). The work it did is already handled by HomeView.onAppear,
    // DiscoverView.onAppear, and startAggressivePreloading.
    
    /// PHASE 1 OPTIMIZATION: Perform background sync
    private func performBackgroundSync() async {
        // Don't sync if user is not authenticated
        let hasSession = await MainActor.run { AuthService.shared.session != nil }
        guard hasSession else {
            return
        }
        
        // PHASE 1 OPTIMIZATION: Perform sync directly without Task.detached wrapper
        // Only sync if needed
        if await SyncManager.shared.needsSync {
            await SyncManager.shared.quickSync()
        }
    }
    
    private func updatePhase(_ phase: StartupPhase) async {
        await MainActor.run {
            self.startupPhase = phase
            self.startupProgress = phase.progress
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Fast auth check
    private func performAuthCheck() async {
        // PHASE 1 OPTIMIZATION: Reduced delay for faster startup
        // Auth check is handled by AuthViewModel with caching
        // This phase is mainly for coordination
        try? await Task.sleep(nanoseconds: 50_000_000) // 0.05s instead of 0.1s
    }
    
    /// PHASE 1 OPTIMIZATION: Load critical data for immediate UI display
    private func loadCriticalData() async {
        // HomeViewModel and DiscoverViewModel loading removed — the real @StateObject
        // instances in HomeView.onAppear and DiscoverView.onAppear handle their own
        // data fetching. Creating throwaway VMs here just duplicated network calls.
    }
    
    /// PHASE 1 OPTIMIZATION: Cancel all background tasks
    func cancelBackgroundTasks() {
        for task in backgroundTasks {
            task.cancel()
        }
        backgroundTasks.removeAll()
        
        startupTask?.cancel()
        startupTask = nil
    }
    
    /// PHASE 1 OPTIMIZATION: Get startup performance metrics
    func getStartupMetrics() -> [String: TimeInterval] {
        // This would track actual timing data
        return [:]
    }
} 