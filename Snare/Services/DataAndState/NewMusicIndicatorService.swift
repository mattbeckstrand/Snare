import Foundation
import SwiftUI

@MainActor
class NewMusicIndicatorService: ObservableObject {
    static let shared = NewMusicIndicatorService()
    
    private let userDefaults = UserDefaults.standard
    private let lastViewedKey = "last_viewed_profile_timestamps"
    private let newMusicCacheKey = "new_music_indicators_cache"
    private let listeningHistoryService = ListeningHistoryService.shared
    
    // Cache for user IDs that have new music
    @Published private var usersWithNewMusic: Set<String> = []

    // Public property to track when indicators change
    @Published var hasNewMusicIndicators: Bool = false

    /// Cooldown: skip redundant updates within this interval (seconds)
    private static let updateCooldown: TimeInterval = 30
    private var lastUpdateTime: Date = .distantPast
    
    private init() {
        // Load cached indicators immediately for instant display
        loadCachedIndicators()
    }
    
    /// Load cached indicators immediately for instant display
    private func loadCachedIndicators() {
        if let data = userDefaults.data(forKey: newMusicCacheKey),
           let cachedUsers = try? JSONDecoder().decode(Set<String>.self, from: data) {
            usersWithNewMusic = cachedUsers
            hasNewMusicIndicators = !cachedUsers.isEmpty
        }
    }
    
    /// Save indicators to cache for instant loading
    private func saveIndicatorsToCache() {
        if let data = try? JSONEncoder().encode(usersWithNewMusic) {
            userDefaults.set(data, forKey: newMusicCacheKey)
        }
    }
    
    /// Check if a user has new music since the last time their profile was viewed
    /// - Parameter userId: The user ID to check
    /// - Returns: True if the user has new music, false otherwise
    func hasNewMusic(for userId: String) -> Bool {
        let hasNew = usersWithNewMusic.contains(userId)
        return hasNew
    }
    
    /// Mark a user's profile as viewed (call this when viewing their profile)
    /// - Parameter userId: The user ID whose profile was viewed
    func markProfileAsViewed(for userId: String) {
        var lastViewed = getLastViewedTimestamps()
        let now = Date()
        lastViewed[userId] = now
        saveLastViewedTimestamps(lastViewed)
        
        // Remove from new music cache since we just viewed their profile
        usersWithNewMusic.remove(userId)
        hasNewMusicIndicators = !usersWithNewMusic.isEmpty
        
        // Save to cache immediately
        saveIndicatorsToCache()
    }
    
    /// Get the last viewed time for a user
    /// - Parameter userId: The user ID to check
    /// - Returns: The last viewed timestamp, or Date.distantPast if never viewed
    func getLastViewedTime(for userId: String) -> Date {
        let lastViewed = getLastViewedTimestamps()
        return lastViewed[userId] ?? Date.distantPast
    }
    
    /// Update the new music indicators for all users
    /// This should be called periodically or when the app becomes active.
    /// Skips if called within the cooldown window unless `force` is true (e.g. pull-to-refresh).
    func updateNewMusicIndicators(force: Bool = false) async {
        let now = Date()
        if !force && now.timeIntervalSince(lastUpdateTime) < Self.updateCooldown {
            return
        }
        lastUpdateTime = now

        do {
            let lastViewed = getLastViewedTimestamps()
            var newUsersWithNewMusic: Set<String> = []
            
            // Get all users that the current user follows
            guard let currentUserId = try? await ProfileService.shared.getCurrentUserId() else {
                return
            }
            
            let followingUsers = try await RelationshipService.shared.fetchFollowing(for: currentUserId)
            let allUserIds = followingUsers.map { $0.id } + [currentUserId.uuidString]

            // Attempt fast-path RPC to get last listen per user in one call
            let uuids: [UUID] = allUserIds.compactMap { UUID(uuidString: $0) }
            let sinceCutoff: Date? = nil
            let lastListenMap: [UUID: Date] = await SupabaseService.shared.fetchLastListenAtForUsers(userIds: uuids, since: sinceCutoff)
            
            // Check each user for new music
            for userId in allUserIds {
                if let lastViewedTime = lastViewed[userId] {
                    // Prefer RPC result if available, fallback to per-user fetch
                    if let uid = UUID(uuidString: userId), let lastListen = lastListenMap[uid] {
                        if lastListen > lastViewedTime {
                            newUsersWithNewMusic.insert(userId)
                        }
                        continue
                    }
                    let hasNewMusic = await checkForNewMusic(userId: userId, since: lastViewedTime)
                    if hasNewMusic {
                        newUsersWithNewMusic.insert(userId)
                    }
                } else {
                    // First time viewing this user, check if they have any recent music
                    if let uid = UUID(uuidString: userId), let lastListen = lastListenMap[uid] {
                        let oneDayAgo = Date().addingTimeInterval(-24 * 60 * 60)
                        if lastListen > oneDayAgo {
                            newUsersWithNewMusic.insert(userId)
                        }
                        continue
                    }
                    let hasRecentMusic = await checkForRecentMusic(userId: userId)
                    if hasRecentMusic {
                        newUsersWithNewMusic.insert(userId)
                    }
                }
            }
            
            await MainActor.run {
                usersWithNewMusic = newUsersWithNewMusic
                hasNewMusicIndicators = !newUsersWithNewMusic.isEmpty
                
                // Save to cache for instant loading next time
                saveIndicatorsToCache()
            }
        } catch {
            // Failed to update indicators
        }
    }
    
    /// Quick update that loads indicators from cache and updates in background.
    /// Respects the same cooldown as `updateNewMusicIndicators`.
    func quickUpdateIndicators(force: Bool = false) async {
        // Load from cache immediately (already done in init)

        // Update in background without blocking UI
        let forceFlag = force
        Task.detached(priority: .background) {
            await self.updateNewMusicIndicators(force: forceFlag)
        }
    }
    
    /// Check if a user has listened to music since a specific time
    /// - Parameters:
    ///   - userId: The user ID to check
    ///   - since: The timestamp to check from
    /// - Returns: True if the user has new music, false otherwise
    private func checkForNewMusic(userId: String, since: Date) async -> Bool {
        do {
            guard let userUUID = UUID(uuidString: userId) else { return false }
            
            // Get the user's most recent listening history
            let recentHistory = try await SupabaseService.shared.fetchBulkMostRecentListeningHistory(userIds: [userUUID], limit: 10)
            
            // Check if any of the recent plays are newer than the last viewed time
            let hasNewMusic = recentHistory.contains { history in
                history.timestamp > since
            }
            
            return hasNewMusic
        } catch {
            return false
        }
    }
    
    /// Check if a user has any recent music (for first-time views)
    /// - Parameter userId: The user ID to check
    /// - Returns: True if the user has recent music, false otherwise
    private func checkForRecentMusic(userId: String) async -> Bool {
        do {
            guard let userUUID = UUID(uuidString: userId) else { return false }
            
            // Check if user has any music in the last 24 hours
            let recentHistory = try await SupabaseService.shared.fetchBulkMostRecentListeningHistory(userIds: [userUUID], limit: 10)
            let oneDayAgo = Date().addingTimeInterval(-24 * 60 * 60)
            
            return recentHistory.contains { history in
                history.timestamp > oneDayAgo
            }
        } catch {
            return false
        }
    }
    
    /// Get the last viewed timestamps from UserDefaults
    /// - Returns: Dictionary mapping user IDs to last viewed timestamps
    private func getLastViewedTimestamps() -> [String: Date] {
        guard let data = userDefaults.data(forKey: lastViewedKey),
              let timestamps = try? JSONDecoder().decode([String: Date].self, from: data) else {
            return [:]
        }
        return timestamps
    }
    
    /// Save the last viewed timestamps to UserDefaults
    /// - Parameter timestamps: Dictionary mapping user IDs to last viewed timestamps
    private func saveLastViewedTimestamps(_ timestamps: [String: Date]) {
        if let data = try? JSONEncoder().encode(timestamps) {
            userDefaults.set(data, forKey: lastViewedKey)
        }
    }
    
    /// Clear all stored data (useful for testing or logout)
    func clearAllData() {
        userDefaults.removeObject(forKey: lastViewedKey)
        usersWithNewMusic.removeAll()
        hasNewMusicIndicators = false
    }
} 
