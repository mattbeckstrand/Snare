import Foundation
import SwiftUI

/// PHASE 1 OPTIMIZATION: Centralized startup performance management
@MainActor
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
        
        // Phase 3: Enhancement data (background)
        await updatePhase(.enhancementData)
        startBackgroundEnhancementData()
        
        // Phase 4: Background sync (non-blocking)
        await updatePhase(.backgroundSync)
        startBackgroundSync()
        
        // Phase 5: Complete
        await updatePhase(.complete)
        await MainActor.run {
            self.isStartupComplete = true
        }
        
        let totalTime = Date().timeIntervalSince(startTime)
        print("🚀 [StartupPerformanceManager] Startup completed in \(String(format: "%.2f", totalTime))s")
    }
    
    /// PHASE 1 OPTIMIZATION: Start background enhancement data loading
    private func startBackgroundEnhancementData() {
        let enhancementTask = Task.detached(priority: .background) {
            await self.loadEnhancementDataInBackground()
        }
        backgroundTasks.append(enhancementTask)
    }
    
    /// PHASE 1 OPTIMIZATION: Start background sync
    private func startBackgroundSync() {
        let syncTask = Task.detached(priority: .background) {
            await self.performBackgroundSync()
        }
        backgroundTasks.append(syncTask)
    }
    
    private func updatePhase(_ phase: StartupPhase) async {
        await MainActor.run {
            self.startupPhase = phase
            self.startupProgress = phase.progress
        }
        print("🚀 [StartupPerformanceManager] Phase: \(phase.rawValue)")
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
        // PHASE 1 OPTIMIZATION: Load critical data in parallel for maximum speed
        await withTaskGroup(of: Void.self) { group in
            // Load essential feed data
            group.addTask {
                await HomeViewModelFactory.create().loadCriticalDataFirst()
            }
            
            // Load essential discovery data using public interface
            group.addTask {
                await DiscoverViewModel.shared.loadCriticalContentFirst()
            }
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Load enhancement data in background
    private func loadEnhancementDataInBackground() async {
        // PHASE 1 OPTIMIZATION: Load enhancement data directly without Task.detached wrapper
        await withTaskGroup(of: Void.self) { group in
            // Load enhancement data for Home
            group.addTask {
                await HomeViewModelFactory.create().loadEnhancementDataInBackground()
            }
            
            // Load enhancement data for Discover using public interface
            group.addTask {
                await DiscoverViewModel.shared.loadEnhancementContentInBackground()
            }
            
            // Load following data
            group.addTask {
                await FollowingMusicViewModel().loadFollowing()
            }
            
            // Update new music indicators
            group.addTask {
                await NewMusicIndicatorService.shared.updateNewMusicIndicators()
            }
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Perform background sync
    private func performBackgroundSync() async {
        // PHASE 1 OPTIMIZATION: Perform sync directly without Task.detached wrapper
        // Only sync if needed
        if SyncManager.shared.needsSync {
            await SyncManager.shared.quickSync()
        }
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