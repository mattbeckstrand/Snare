import SwiftUI
import Foundation

@MainActor
class SyncManager: ObservableObject {
    static let shared = SyncManager()
    
    @Published var isSyncing: Bool = false
    @Published var lastSyncDate: Date?
    @Published var syncStatus: String = ""
    
    private let spotifyService = SpotifyService.shared
    private let appleMusicService = AppleMusicService.shared
    private let musicService = MusicService.shared
    private let musicServiceManager = MusicServiceManager.shared
    private let loadingStateManager = LoadingStateManager.shared
    
    // Enhanced sync management
    private let minSyncInterval: TimeInterval = 60 // 1 minute minimum between syncs
    private let backgroundSyncInterval: TimeInterval = 300 // 5 minutes for background sync
    private var backgroundSyncTask: Task<Void, Never>?
    
    // Performance tracking
    private var syncPerformanceMetrics: [String: TimeInterval] = [:]
    
    // Intelligent sync scheduling
    private var lastUserActivity: Date = Date()
    private var shouldSyncOnlyWhenActive = true
    
    private init() {
        // Load last sync date from UserDefaults
        if let lastSync = UserDefaults.standard.object(forKey: "last_sync_date") as? Date {
            self.lastSyncDate = lastSync
        }
        
        // Start background sync task
        startBackgroundSync()
        
        // Monitor user activity
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(userActivityDetected),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }
    
    @objc private func userActivityDetected() {
        lastUserActivity = Date()
    }
    
    /// Start background sync with intelligent scheduling
    private func startBackgroundSync() {
        backgroundSyncTask = Task {
            while !Task.isCancelled {
                // Wait for background sync interval
                try? await Task.sleep(nanoseconds: UInt64(backgroundSyncInterval * 1_000_000_000))
                
                // Only sync if user has been active recently or sync is needed
                let timeSinceActivity = Date().timeIntervalSince(lastUserActivity)
                let shouldSync = !shouldSyncOnlyWhenActive || timeSinceActivity < 600 // 10 minutes
                
                if shouldSync && needsSync {
                    await performIntelligentSync()
                }
            }
        }
    }
    
    /// Perform intelligent sync with reduced resource usage
    private func performIntelligentSync() async {
        // Prevent concurrent syncs
        guard !isSyncing else { return }
        
        isSyncing = true
        loadingStateManager.startLoading("background_sync", message: "Syncing in background...")
        
        defer {
            isSyncing = false
            loadingStateManager.stopLoading("background_sync")
            lastSyncDate = Date()
            UserDefaults.standard.set(lastSyncDate, forKey: "last_sync_date")
        }
        
        let startTime = Date()
        
        // Perform lightweight sync in background
        await withTaskGroup(of: Int.self) { group in
            group.addTask {
                await self.syncSpotifyOptimized()
            }
            
            group.addTask {
                await self.syncAppleMusicOptimized()
            }
            
            var totalNewSongs = 0
            for await count in group {
                totalNewSongs += count
            }
            
            await MainActor.run {
                self.syncStatus = totalNewSongs > 0 ? "Synced \(totalNewSongs) new songs" : "Up to date"
            }
        }
        
        let syncTime = Date().timeIntervalSince(startTime)
        syncPerformanceMetrics["background_sync"] = syncTime
    }
    
    func sync() async {
        // Prevent concurrent syncs
        guard !isSyncing else { 
            return 
        }
        
        // Don't sync if user is not authenticated
        guard AuthService.shared.session != nil else { 
            return 
        }
        
        // Check minimum interval
        if let lastSync = lastSyncDate,
           Date().timeIntervalSince(lastSync) < minSyncInterval {
            return
        }
        
        isSyncing = true
        loadingStateManager.startMusicSync()
        
        let startTime = Date()
        
        // Enhanced safety watchdog with better error handling
        let watchdogTask = Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: 60 * 1_000_000_000) // 60-second guard
            await MainActor.run {
                if let self = self, self.isSyncing {
                    self.isSyncing = false
                    self.loadingStateManager.stopMusicSync()
                    self.syncStatus = "Sync timed out"
                }
            }
        }
        
        defer {
            watchdogTask.cancel()
            isSyncing = false
            loadingStateManager.stopMusicSync()
            lastSyncDate = Date()
            UserDefaults.standard.set(lastSyncDate, forKey: "last_sync_date")
        }
        
        // Parallel sync for better performance
        let (spotifyCount, appleMusicCount) = await withTaskGroup(of: (String, Int).self) { group in
            group.addTask {
                let count = await self.syncSpotifyOptimized()
                return ("spotify", count)
            }
            
            group.addTask {
                let count = await self.syncAppleMusicOptimized()
                return ("appleMusic", count)
            }
            
            var results: [String: Int] = [:]
            for await (platform, count) in group {
                results[platform] = count
            }
            
            return (results["spotify"] ?? 0, results["appleMusic"] ?? 0)
        }
        
        let totalNewSongs = spotifyCount + appleMusicCount
        let syncTime = Date().timeIntervalSince(startTime)
        
        syncPerformanceMetrics["full_sync"] = syncTime
        syncStatus = totalNewSongs > 0 ? "Synced \(totalNewSongs) new songs" : "Already up to date"
        
        // Post notification that sync is complete
        await MainActor.run {
            NotificationCenter.default.post(name: .recentPlaysUpdated, object: nil)
        }
    }
    
    /// Enhanced sync with better coordination and cache management
    func enhancedSync() async -> Bool {
        print("[SyncManager] enhancedSync begin")
        let startTime = Date()
        
        // Prevent concurrent syncs
        guard !isSyncing else { 
            print("[SyncManager] enhancedSync skipped - sync already in progress")
            return false
        }
        
        do {
            // Perform the sync
            await sync()
            
            // Wait a moment for all operations to complete
            try await Task.sleep(nanoseconds: 1_500_000_000) // 1.5 seconds
            
            let elapsed = Date().timeIntervalSince(startTime)
            print("[SyncManager] enhancedSync end, elapsed=\(String(format: "%.2f", elapsed))s")
            
            return true
        } catch {
            let elapsed = Date().timeIntervalSince(startTime)
            print("[SyncManager] enhancedSync failed, elapsed=\(String(format: "%.2f", elapsed))s, error=\(error.localizedDescription)")
            return false
        }
    }
    
    /// Quick sync with better coordination - SIMPLIFIED to prevent crashes
    func quickSyncWithCoordination() async -> Bool {
        print("[SyncManager] quickSyncWithCoordination begin")
        let startTime = Date()
        
        // Prevent concurrent syncs
        guard !isSyncing else { 
            print("[SyncManager] quickSyncWithCoordination skipped - sync already in progress")
            return false
        }
        
        // Add timeout protection
        let syncTask = Task {
            do {
                // Perform a lightweight sync using the existing performIntelligentSync method
                await performIntelligentSync()
                
                // Wait for operations to complete
                try await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
                
                return true
            } catch {
                print("[SyncManager] quickSyncWithCoordination error: \(error.localizedDescription)")
                return false
            }
        }
        
        let timeoutTask = Task {
            try? await Task.sleep(nanoseconds: 30_000_000_000) // 30 seconds timeout
            syncTask.cancel()
        }
        
        // Wait for sync to complete or timeout
        let result = await syncTask.value
        timeoutTask.cancel()
        
        let elapsed = Date().timeIntervalSince(startTime)
        if result {
            print("[SyncManager] quickSyncWithCoordination end, elapsed=\(String(format: "%.2f", elapsed))s")
        } else {
            print("[SyncManager] quickSyncWithCoordination failed, elapsed=\(String(format: "%.2f", elapsed))s")
        }
        
        return result
    }
    
    /// Optimized Spotify sync with better error handling
    private func syncSpotifyOptimized() async -> Int {
        // Check if Spotify is authorized by ensuring we have stored tokens
        do {
            let connection = try await SpotifyAuthService.shared.getTokens()
            guard connection != nil else { return 0 }
        } catch {
            return 0
        }
        
        let startTime = Date()
        
        do {
            // Get recent plays from Spotify (limit to recent items)
            let recentPlays = try await spotifyService.getRecentlyPlayed(limit: 50)
            
            // Intelligent deduplication using last sync timestamp
            let lastSpotifySync = UserDefaults.standard.object(forKey: "last_spotify_sync") as? Date
            let newSongs = recentPlays.filter { song in
                guard let playedAt = song.playedAt else { return false }
                return lastSpotifySync == nil || playedAt > lastSpotifySync!
            }
            
            // Batch process new songs for better performance
            var storedCount = 0
            if !newSongs.isEmpty {
                storedCount = await batchStoreSongs(newSongs)
            }
            
            // Update last sync timestamp
            if let mostRecent = recentPlays.first?.playedAt {
                UserDefaults.standard.set(mostRecent, forKey: "last_spotify_sync")
            }
            
            let syncTime = Date().timeIntervalSince(startTime)
            syncPerformanceMetrics["spotify_sync"] = syncTime
            
            return storedCount
            
        } catch {
            return 0
        }
    }
    
    /// Optimized Apple Music sync with better error handling
    private func syncAppleMusicOptimized() async -> Int {
        // Check if Apple Music is authorized
        guard await AppleMusicAuthService.shared.isAuthorized() else {
            return 0
        }
        
        let startTime = Date()
        
        do {
            // Get recent plays from Apple Music (Apple API allows max 30)
            let recentPlays = try await appleMusicService.getRecentlyPlayed(limit: 30)
            
            // Intelligent deduplication using last sync timestamp
            let lastAppleMusicSync = UserDefaults.standard.object(forKey: "last_apple_music_sync") as? Date
            let newSongs = recentPlays.filter { song in
                guard let playedAt = song.playedAt else { return false }
                return lastAppleMusicSync == nil || playedAt > lastAppleMusicSync!
            }
            
            // Batch process new songs for better performance
            var storedCount = 0
            if !newSongs.isEmpty {
                storedCount = await batchStoreSongs(newSongs)
            }
            
            // Update last sync timestamp
            if let mostRecent = recentPlays.first?.playedAt {
                UserDefaults.standard.set(mostRecent, forKey: "last_apple_music_sync")
            }
            
            let syncTime = Date().timeIntervalSince(startTime)
            syncPerformanceMetrics["apple_music_sync"] = syncTime
            
            return storedCount
            
        } catch {
            return 0
        }
    }
    
    /// Batch store songs for better performance
    private func batchStoreSongs(_ songs: [Song]) async -> Int {
        var storedCount = 0
        
        // Process songs in batches to avoid overwhelming the database
        let batchSize = 10
        let batches = songs.chunked(into: batchSize)
        
        for batch in batches {
            await withTaskGroup(of: Bool.self) { group in
                for song in batch {
                    group.addTask {
                        do {
                            try await self.musicService.storeSong(song)
                            return true
                        } catch {
                            return false
                        }
                    }
                }
                
                for await success in group {
                    if success {
                        storedCount += 1
                    }
                }
            }
        }
        
        return storedCount
    }
    
    /// PHASE 1 OPTIMIZATION: Enhanced quick sync for initial load with reduced resource usage
    func quickSync() async {
        guard !isSyncing else { return }
        
        // Don't sync if user is not authenticated
        guard AuthService.shared.session != nil else { 
            return 
        }
        
        isSyncing = true
        loadingStateManager.startLoading("quick_sync", message: "Updating...")
        
        let startTime = Date()
        print("[Refresh] quickSync begin")
        
        // PHASE 1 OPTIMIZATION: Reduced timeout from 20 to 12 seconds
        let watchdogTask = Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: 12 * 1_000_000_000) // 12 s timeout instead of 20
            await MainActor.run {
                if let self = self, self.isSyncing {
                    self.isSyncing = false
                    self.loadingStateManager.stopLoading("quick_sync")
                    self.syncStatus = "Quick sync timed out"
                }
            }
        }
        
        defer {
            watchdogTask.cancel()
            isSyncing = false
            loadingStateManager.stopLoading("quick_sync")
            let elapsed = Date().timeIntervalSince(startTime)
            print("[Refresh] quickSync end, elapsed=\(String(format: "%.2f", elapsed))s")
        }
        
        // PHASE 1 OPTIMIZATION: Use ListeningHistoryService for better performance with reduced scope
        let (appleMusicCount, spotifyCount) = await withTaskGroup(of: (String, Int).self) { group in
            group.addTask {
                // PHASE 1 OPTIMIZATION: Only sync recent history for quick sync
                let count = await ListeningHistoryService.shared.syncAppleMusicHistory(limit: 10) // Limit to 10 recent tracks
                return ("appleMusic", count)
            }
            
            group.addTask {
                // PHASE 1 OPTIMIZATION: Only sync recent history for quick sync
                let count = await ListeningHistoryService.shared.syncSpotifyHistory(limit: 10) // Limit to 10 recent tracks
                return ("spotify", count)
            }
            
            var results: [String: Int] = [:]
            for await (platform, count) in group {
                print("[Refresh] quickSync result: \(platform)=\(count)")
                results[platform] = count
            }
            
            return (results["appleMusic"] ?? 0, results["spotify"] ?? 0)
        }
        
        let totalNewSongs = appleMusicCount + spotifyCount
        let syncTime = Date().timeIntervalSince(startTime)
        
        syncPerformanceMetrics["quick_sync"] = syncTime
        
        if totalNewSongs > 0 {
            syncStatus = "Updated with \(totalNewSongs) new songs"
        }
        
    }
    
    // Reset sync state (useful for debugging)
    func resetSyncState() {
        UserDefaults.standard.removeObject(forKey: "last_spotify_sync")
        UserDefaults.standard.removeObject(forKey: "last_apple_music_sync")
        UserDefaults.standard.removeObject(forKey: "last_sync_date")
        lastSyncDate = nil
        syncPerformanceMetrics.removeAll()
    }
    
    // Enhanced sync check with intelligent timing
    var needsSync: Bool {
        guard let lastSync = lastSyncDate else { return true }
        
        // Check if user has been active recently
        let timeSinceActivity = Date().timeIntervalSince(lastUserActivity)
        let userActiveRecently = timeSinceActivity < 600 // 10 minutes
        
        // Check if user has platform connections (more aggressive sync for connected users)
        let hasConnections = musicServiceManager.hasAnyConnection
        
        // STARTUP FIX: Be more aggressive on app startup (when user was inactive for >30 minutes)
        let isAppStartup = timeSinceActivity > 1800 // 30 minutes of inactivity suggests app restart
        let timeSinceLastSync = Date().timeIntervalSince(lastSync)
        
        if isAppStartup && hasConnections {
            // On startup with connections, sync if it's been more than 5 minutes (very aggressive)
            return timeSinceLastSync > 300 // 5 minutes
        } else if isAppStartup {
            // On startup without connections, sync if it's been more than 10 minutes
            return timeSinceLastSync > 600 // 10 minutes
        }
        
        // More frequent syncs when user is active and has connections
        let baseInterval: TimeInterval = userActiveRecently ? 300 : 1800 // 5 minutes vs 30 minutes
        let syncInterval = hasConnections ? baseInterval : baseInterval * 2 // Double interval if no connections
        
        return timeSinceLastSync > syncInterval
    }
    
    /// Get performance metrics for debugging
    func getPerformanceMetrics() -> [String: TimeInterval] {
        return syncPerformanceMetrics
    }
    
    /// Enable/disable sync-only-when-active mode
    func setSyncOnlyWhenActive(_ enabled: Bool) {
        shouldSyncOnlyWhenActive = enabled
    }
    
    deinit {
        backgroundSyncTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - Array Extension for Chunking

extension Array {
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
