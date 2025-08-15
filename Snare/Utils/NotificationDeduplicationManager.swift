import Foundation

/// Centralized notification deduplication manager to prevent notification spam
/// and ensure each notification type is processed only once per sync operation
@MainActor
class NotificationDeduplicationManager: ObservableObject {
    static let shared = NotificationDeduplicationManager()
    
    // MARK: - Properties
    
    /// Track the last processed notification for each type
    private var lastProcessedNotifications: [String: String] = [:]
    
    /// Track processing state for each notification type
    private var processingNotifications: Set<String> = []
    
    /// Cooldown periods for different notification types (in seconds)
    private let cooldownPeriods: [String: TimeInterval] = [
        "homeViewRefreshed": 0.5,        // 0.5 seconds between home view refresh notifications (reduced from 1.0)
        "appDidLaunch": 5.0,             // 5 seconds between app launch notifications (reduced from 10.0)
        "listeningHistorySynced": 2.0    // 2 seconds between sync notifications (reduced from 3.0)
    ]
    
    /// Default cooldown period for unknown notification types
    private let defaultCooldown: TimeInterval = 2.0
    
    private init() {
        // Load previously processed notifications from UserDefaults
        loadProcessedNotifications()
    }
    
    // MARK: - Public Methods
    
    /// Check if a notification should be processed (deduplication logic)
    /// - Parameters:
    ///   - notificationName: The name of the notification
    ///   - operationId: A unique identifier for the operation (e.g., sync ID, timestamp)
    ///   - content: Optional content hash for content-based deduplication
    /// - Returns: True if the notification should be processed, false if it should be skipped
    func shouldProcessNotification(name: String, operationId: String, content: String? = nil) -> Bool {
        let notificationKey = name
        
        // Check if we're currently processing this notification type
        if processingNotifications.contains(notificationKey) {
            print("NotificationDeduplicationManager: Skipping \(name) - already processing")
            return false
        }
        
        // Create a unique operation identifier that includes content
        let uniqueOperationId = content != nil ? "\(operationId)_\(content!)" : operationId
        
        // Check if we've processed this exact operation recently
        let lastProcessed = lastProcessedNotifications[notificationKey]
        if lastProcessed == uniqueOperationId {
            print("NotificationDeduplicationManager: Skipping \(name) - operation already processed")
            return false
        }
        
        // Check cooldown period
        let cooldown = cooldownPeriods[name] ?? defaultCooldown
        if let lastProcessedTime = getLastProcessedTime(for: notificationKey) {
            let timeSinceLastProcessed = Date().timeIntervalSince(lastProcessedTime)
            if timeSinceLastProcessed < cooldown {
                print("NotificationDeduplicationManager: Skipping \(name) - cooldown period not met (\(timeSinceLastProcessed)s < \(cooldown)s)")
                return false
            }
        }
        
        // Mark as processing and record the operation
        processingNotifications.insert(notificationKey)
        lastProcessedNotifications[notificationKey] = uniqueOperationId
        setLastProcessedTime(for: notificationKey, time: Date())
        
        // Schedule reset of processing flag
        scheduleProcessingReset(for: notificationKey, after: cooldown)
        
        print("NotificationDeduplicationManager: Allowing \(name) - operation ID: \(uniqueOperationId)")
        return true
    }
    
    /// Mark a notification as completed (useful for manual control)
    /// - Parameter notificationName: The name of the notification
    func markNotificationCompleted(_ notificationName: String) {
        processingNotifications.remove(notificationName)
        print("NotificationDeduplicationManager: Marked \(notificationName) as completed")
    }
    
    /// Clear all deduplication state (useful for debugging or reset)
    func clearAllState() {
        lastProcessedNotifications.removeAll()
        processingNotifications.removeAll()
        clearUserDefaults()
        print("NotificationDeduplicationManager: Cleared all deduplication state")
    }
    
    // MARK: - Private Methods
    
    /// Schedule reset of processing flag after cooldown period
    private func scheduleProcessingReset(for notificationName: String, after cooldown: TimeInterval) {
        Task {
            try? await Task.sleep(nanoseconds: UInt64(cooldown * 1_000_000_000))
            await MainActor.run {
                self.processingNotifications.remove(notificationName)
                print("NotificationDeduplicationManager: Reset processing flag for \(notificationName)")
            }
        }
    }
    
    /// Immediate reset of processing flag (for manual control)
    func resetProcessingFlag(for notificationName: String) {
        processingNotifications.remove(notificationName)
        print("NotificationDeduplicationManager: Immediately reset processing flag for \(notificationName)")
    }
    
    /// Get the last processed time for a notification type
    private func getLastProcessedTime(for notificationName: String) -> Date? {
        let key = "NotificationDeduplication_\(notificationName)_LastProcessed"
        let timestamp = UserDefaults.standard.double(forKey: key)
        return timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
    }
    
    /// Set the last processed time for a notification type
    private func setLastProcessedTime(for notificationName: String, time: Date) {
        let key = "NotificationDeduplication_\(notificationName)_LastProcessed"
        UserDefaults.standard.set(time.timeIntervalSince1970, forKey: key)
    }
    
    /// Load previously processed notifications from UserDefaults
    private func loadProcessedNotifications() {
        // This could be expanded to load more persistent state if needed
        print("NotificationDeduplicationManager: Loaded deduplication state from UserDefaults")
    }
    
    /// Clear UserDefaults for this manager
    private func clearUserDefaults() {
        let domain = UserDefaults.standard.dictionaryRepresentation()
        for key in domain.keys {
            if key.hasPrefix("NotificationDeduplication_") {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }
}
