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
    private let minSyncInterval: TimeInterval = 30 // 30 seconds minimum between syncs (more responsive)
    private let backgroundSyncInterval: TimeInterval = 120 // 2 minutes for background sync (more frequent)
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
        
        isSyncing = true
        loadingStateManager.startMusicSync()
        
        defer {
            isSyncing = false
            loadingStateManager.stopMusicSync()
            lastSyncDate = Date()
            UserDefaults.standard.set(lastSyncDate, forKey: "last_sync_date")
        }
        
        // Use ListeningHistoryService for sync
        await ListeningHistoryService.shared.syncAllPlatforms()
        
        syncStatus = "Sync completed"
        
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
    
    /// Quick sync for initial load
    func quickSync() async {
        guard !isSyncing else { return }
        
        // Don't sync if user is not authenticated
        guard AuthService.shared.session != nil else { 
            return 
        }
        
        isSyncing = true
        loadingStateManager.startLoading("quick_sync", message: "Updating...")
        
        defer {
            isSyncing = false
            loadingStateManager.stopLoading("quick_sync")
            lastSyncDate = Date()
            UserDefaults.standard.set(lastSyncDate, forKey: "last_sync_date")
        }
        
        // Use ListeningHistoryService for sync
        await ListeningHistoryService.shared.syncAllPlatforms()
        
        syncStatus = "Quick sync completed"
    }
    
    // Reset sync state (useful for debugging)
    func resetSyncState() {
        UserDefaults.standard.removeObject(forKey: "last_spotify_sync")
        UserDefaults.standard.removeObject(forKey: "last_apple_music_sync")
        UserDefaults.standard.removeObject(forKey: "last_sync_date")
        lastSyncDate = nil
        syncPerformanceMetrics.removeAll()
    }
    
    // Simple sync check
    var needsSync: Bool {
        guard let lastSync = lastSyncDate else { return true }
        
        // Sync if it's been more than 5 minutes since last sync
        let timeSinceLastSync = Date().timeIntervalSince(lastSync)
        return timeSinceLastSync > 300 // 5 minutes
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
