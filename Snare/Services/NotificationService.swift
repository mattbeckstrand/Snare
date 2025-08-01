import Foundation
import Supabase
import Realtime

// MARK: - String Extension for nil/empty checking
extension Optional where Wrapped == String {
    var isNilOrEmpty: Bool {
        return self?.isEmpty ?? true
    }
}

// MARK: - Notification Types
enum NotificationType: String, CaseIterable, Codable {
    case like = "like"
    case comment = "comment"
    case follow = "follow"
    case followRequest = "follow_request"
    case repost = "repost"
    case message = "message"
    case mention = "mention"
    case listeningActivity = "listening_activity"
    
    var icon: String {
        switch self {
        case .like: return "heart.fill"
        case .comment: return "message.fill"
        case .follow: return "person.badge.plus"
        case .followRequest: return "person.badge.plus"
        case .repost: return "arrow.triangle.2.circlepath"
        case .message: return "envelope.fill"
        case .mention: return "at"
        case .listeningActivity: return "music.note"
        }
    }
    
    var color: String {
        switch self {
        case .like: return "red"
        case .comment: return "blue"
        case .follow: return "green"
        case .followRequest: return "orange"
        case .repost: return "blue"
        case .message: return "purple"
        case .mention: return "orange"
        case .listeningActivity: return "orange"
        }
    }
}

// MARK: - Unified Notification Data
struct UnifiedNotificationData: Codable {
    let actorId: String
    let actorDisplayName: String
    let actorUsername: String
    let actorAvatarUrl: String?
    let contentId: String?
    let contentType: String?
    let contentTitle: String?
    let contentPreview: String?
    let navigationTarget: String
    let navigationData: [String: String]
    let actionData: [String: String]? // Changed from [String: Any]? to [String: String]?
    
    enum CodingKeys: String, CodingKey {
        case actorId
        case actorDisplayName
        case actorUsername
        case actorAvatarUrl
        case contentId
        case contentType
        case contentTitle
        case contentPreview
        case navigationTarget
        case navigationData
        case actionData
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // Handle nullable actor fields
        if let actorIdValue = try? container.decode(String.self, forKey: .actorId) {
            actorId = actorIdValue
        } else {
            actorId = ""
        }
        
        if let actorDisplayNameValue = try? container.decode(String.self, forKey: .actorDisplayName) {
            actorDisplayName = actorDisplayNameValue
        } else {
            actorDisplayName = "Someone"
        }
        
        if let actorUsernameValue = try? container.decode(String.self, forKey: .actorUsername) {
            actorUsername = actorUsernameValue
        } else {
            actorUsername = ""
        }
        
        // Ensure we always have an avatar URL, with fallback to generated avatar
        if let avatarUrl = try container.decodeIfPresent(String.self, forKey: .actorAvatarUrl), !avatarUrl.isEmpty {
            actorAvatarUrl = avatarUrl
        } else {
            // Generate a fallback avatar using the actor ID or username
            let seed = actorId.isEmpty ? actorUsername : actorId
            actorAvatarUrl = "https://api.dicebear.com/7.x/avataaars/svg?seed=\(seed)"
        }
        
        contentId = try container.decodeIfPresent(String.self, forKey: .contentId)
        contentType = try container.decodeIfPresent(String.self, forKey: .contentType)
        contentTitle = try container.decodeIfPresent(String.self, forKey: .contentTitle)
        contentPreview = try container.decodeIfPresent(String.self, forKey: .contentPreview)
        
        // Handle nullable navigation target
        if let navigationTargetValue = try? container.decode(String.self, forKey: .navigationTarget) {
            navigationTarget = navigationTargetValue
        } else {
            navigationTarget = "user_profile"
        }
        
        // Decode navigation data
        if let navData = try? container.decode([String: String].self, forKey: .navigationData) {
            navigationData = navData
        } else {
            navigationData = [:]
        }
        
        // Decode action data as [String: String] instead of [String: Any]
        actionData = try container.decodeIfPresent([String: String].self, forKey: .actionData)
    }
    
    // Custom initializer for creating instances
    init(
        actorId: String,
        actorDisplayName: String,
        actorUsername: String,
        actorAvatarUrl: String?,
        contentId: String?,
        contentType: String?,
        contentTitle: String?,
        contentPreview: String?,
        navigationTarget: String,
        navigationData: [String: String],
        actionData: [String: String]?
    ) {
        self.actorId = actorId
        self.actorDisplayName = actorDisplayName
        self.actorUsername = actorUsername
        
        // Ensure we always have an avatar URL
        if let avatarUrl = actorAvatarUrl, !avatarUrl.isEmpty {
            self.actorAvatarUrl = avatarUrl
        } else {
            // Generate a fallback avatar
            let seed = actorId.isEmpty ? actorUsername : actorId
            self.actorAvatarUrl = "https://api.dicebear.com/7.x/avataaars/svg?seed=\(seed)"
        }
        
        self.contentId = contentId
        self.contentType = contentType
        self.contentTitle = contentTitle
        self.contentPreview = contentPreview
        self.navigationTarget = navigationTarget
        self.navigationData = navigationData
        self.actionData = actionData
    }
}



// MARK: - Individual Notification Result
struct IndividualNotificationResult: Codable {
    let id: UUID
    let type: String
    let message: String
    let actorId: UUID
    let actorDisplayName: String
    let actorAvatarUrl: String
    let contentId: UUID?
    let contentTitle: String?
    let contentType: String?
    let isRead: Bool
    let createdAt: Date
    let unifiedData: [String: String]?
    
    enum CodingKeys: String, CodingKey {
        case id
        case type
        case message
        case actorId = "actor_id"
        case actorDisplayName = "actor_display_name"
        case actorAvatarUrl = "actor_avatar_url"
        case contentId = "content_id"
        case contentTitle = "content_title"
        case contentType = "content_type"
        case isRead = "is_read"
        case createdAt = "created_at"
        case unifiedData = "unified_data"
    }
}

// MARK: - Individual Notification Model
struct IndividualNotification: Identifiable, Codable {
    let id: UUID
    let type: NotificationType
    let message: String
    let actorId: UUID
    let actorDisplayName: String
    let actorAvatarUrl: String
    let contentId: UUID?
    let contentTitle: String?
    let contentType: String?
    let isRead: Bool
    let createdAt: Date
    let unifiedData: [String: String]?
    
    var navigationTarget: String {
        switch type {
        case .like, .comment, .repost:
            return contentType == "review" ? "review_detail" : "discovery_detail"
        case .follow, .followRequest:
            return "user_profile"
        case .mention:
            return "comment_detail"
        case .message, .listeningActivity:
            return "home"
        }
    }
    
    var navigationData: [String: String] {
        var data: [String: String] = [:]
        
        switch type {
        case .like, .comment, .repost:
            if let contentId = contentId {
                if contentType == "review" {
                    data["review_id"] = contentId.uuidString
                } else if contentType == "discovery" {
                    data["discovery_id"] = contentId.uuidString
                }
            }
        case .follow, .followRequest:
            data["user_id"] = actorId.uuidString
        case .mention:
            if let contentId = contentId {
                data["comment_id"] = contentId.uuidString
            }
        case .message, .listeningActivity:
            break
        }
        
        return data
    }
    
    // Custom initializer to create from IndividualNotificationResult
    init(from result: IndividualNotificationResult) {
        self.id = result.id
        self.type = NotificationType(rawValue: result.type) ?? .like
        self.message = result.message
        self.actorId = result.actorId
        self.actorDisplayName = result.actorDisplayName
        self.actorAvatarUrl = result.actorAvatarUrl
        self.contentId = result.contentId
        self.contentTitle = result.contentTitle
        self.contentType = result.contentType
        self.isRead = result.isRead
        self.createdAt = result.createdAt
        self.unifiedData = result.unifiedData
    }
    
    // Custom initializer for creating with custom isRead value
    init(
        id: UUID,
        type: NotificationType,
        message: String,
        actorId: UUID,
        actorDisplayName: String,
        actorAvatarUrl: String,
        contentId: UUID?,
        contentTitle: String?,
        contentType: String?,
        isRead: Bool,
        createdAt: Date,
        unifiedData: [String: String]?
    ) {
        self.id = id
        self.type = type
        self.message = message
        self.actorId = actorId
        self.actorDisplayName = actorDisplayName
        self.actorAvatarUrl = actorAvatarUrl
        self.contentId = contentId
        self.contentTitle = contentTitle
        self.contentType = contentType
        self.isRead = isRead
        self.createdAt = createdAt
        self.unifiedData = unifiedData
    }
    

}

// MARK: - Main Notification Service
@MainActor
class NotificationService: ObservableObject {
    static let shared = NotificationService()
    
    private let client: SupabaseClient
    @Published var individualNotifications: [IndividualNotification] = []
    @Published var unreadCount: Int = 0
    @Published var isLoading = false
    @Published var error: String?
    
    private var realtimeChannel: RealtimeChannel?
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - Core Methods
    
    /// Fetch individual notifications using the new database function
    func fetchIndividualNotifications(limit: Int = 50, offset: Int = 0, showOnlyFollows: Bool = false) async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            isLoading = true
            error = nil
            
            print("🔔 [NotificationService] Fetching individual notifications...")
            
            struct RPCParams: Encodable {
                let p_user_id: UUID
                let p_limit: Int
                let p_offset: Int
                let p_show_only_follows: Bool
            }
            
            let params = RPCParams(
                p_user_id: userId,
                p_limit: limit,
                p_offset: offset,
                p_show_only_follows: showOnlyFollows
            )
            
            let results: [IndividualNotificationResult] = try await client
                .rpc("get_individual_notifications", params: params)
                .execute()
                .value
            
            print("🔔 [NotificationService] Received \(results.count) individual notifications")
            
            // Convert to IndividualNotification objects
            let notifications = results.map { result in
                IndividualNotification(from: result)
            }
            
            if offset == 0 {
                self.individualNotifications = notifications
            } else {
                self.individualNotifications.append(contentsOf: notifications)
            }
            
            // Update unread count
            self.unreadCount = self.individualNotifications.filter { !$0.isRead }.count
            PushNotificationService.shared.setBadgeCount(self.unreadCount)
            self.isLoading = false
            
        } catch {
            print("❌ [NotificationService] Error fetching individual notifications: \(error)")
            
            // Provide more specific error messages
            let errorMessage: String
            if error.localizedDescription.contains("cancelled") {
                errorMessage = "Request was cancelled. Please try again."
            } else if error.localizedDescription.contains("network") || error.localizedDescription.contains("connection") {
                errorMessage = "Network error. Please check your connection and try again."
            } else if error.localizedDescription.contains("unauthorized") || error.localizedDescription.contains("401") {
                errorMessage = "Authentication error. Please sign in again."
            } else {
                errorMessage = "Failed to load notifications. Please try again."
            }
            
            self.error = errorMessage
            self.isLoading = false
        }
    }
    

    
    /// Clear all notifications
    func clearAllNotifications() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            try await client
                .from("notifications")
                .delete()
                .eq("user_id", value: userId.uuidString)
                .execute()
            
            // Update local state
            individualNotifications.removeAll()
            unreadCount = 0
            PushNotificationService.shared.setBadgeCount(0)
            
        } catch {
            print("❌ [NotificationService] Error clearing notifications: \(error)")
        }
    }
    
    /// Get unread notification count
    func fetchUnreadCount() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            let result: Int = try await client
                .rpc("get_unread_notification_count", params: ["p_user_id": userId.uuidString])
                .execute()
                .value
            
            unreadCount = result
            PushNotificationService.shared.setBadgeCount(unreadCount)
            
        } catch {
            print("❌ [NotificationService] Error fetching unread count: \(error)")
        }
    }
    

    
    // MARK: - Real-time Subscriptions
    
    /// Subscribe to real-time notifications
    func subscribeToNotifications() {
        guard realtimeChannel == nil else {
            print("🔔 [NotificationService] Already subscribed to notifications")
            return
        }
        
        Task {
            do {
                let session = try await client.auth.session
                let userId = session.user.id
                
                // Connect to realtime
                client.realtime.connect()
                
                let channel = client.realtime.channel("realtime:public:notifications")
                
                // Listen for new notifications
                channel.on(
                    "postgres_changes",
                    filter: ChannelFilter(
                        event: "INSERT",
                        schema: "public",
                        table: "notifications",
                        filter: "user_id=eq.\(userId.uuidString)"
                    )
                ) { [weak self] message in
                    Task { @MainActor in
                        await self?.handleNewNotification()
                    }
                }
                
                // Listen for notification updates (mark as read)
                channel.on(
                    "postgres_changes",
                    filter: ChannelFilter(
                        event: "UPDATE",
                        schema: "public",
                        table: "notifications",
                        filter: "user_id=eq.\(userId.uuidString)"
                    )
                ) { [weak self] message in
                    Task { @MainActor in
                        await self?.handleNotificationUpdate()
                    }
                }
                
                await channel.subscribe()
                realtimeChannel = channel
                
                print("🔔 [NotificationService] Successfully subscribed to real-time notifications")
                
            } catch {
                print("❌ [NotificationService] Failed to subscribe to notifications: \(error)")
            }
        }
    }
    
    /// Unsubscribe from real-time notifications
    func unsubscribeFromNotifications() {
        if let channel = realtimeChannel {
            channel.unsubscribe()
            realtimeChannel = nil
            print("🔔 [NotificationService] Unsubscribed from real-time notifications")
        }
    }
    
    /// Handle new notification
    private func handleNewNotification() async {
        // Refresh the first page of notifications
        await fetchIndividualNotifications(limit: 50, offset: 0, showOnlyFollows: false)
    }
    
    /// Handle notification update
    private func handleNotificationUpdate() async {
        // Only refresh unread count, don't refresh the notifications list
        // to avoid overriding local state changes
        await fetchUnreadCount()
    }
    
    // MARK: - Utility Methods
    
    /// Clear error state
    func clearError() {
        error = nil
    }
    
    /// Legacy method for backward compatibility
    func fetchNotifications(limit: Int = 50, offset: Int = 0) async {
        await fetchIndividualNotifications(limit: limit, offset: offset, showOnlyFollows: false)
    }
}

// MARK: - Deep Link Integration
extension NotificationService {

    
    // MARK: - Individual Notification Management
    
    /// Mark an individual notification as read
    func markIndividualAsRead(_ notificationId: UUID) async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            let params: [String: String] = [
                "p_user_id": userId.uuidString,
                "p_notification_id": notificationId.uuidString
            ]
            
            try await client
                .rpc("mark_individual_notification_read", params: params)
                .execute()
            
            print("✅ [NotificationService] Marked individual notification as read: \(notificationId)")
            
            // Immediately update the local notification to show as read
            if let index = individualNotifications.firstIndex(where: { $0.id == notificationId }) {
                individualNotifications[index] = IndividualNotification(
                    id: individualNotifications[index].id,
                    type: individualNotifications[index].type,
                    message: individualNotifications[index].message,
                    actorId: individualNotifications[index].actorId,
                    actorDisplayName: individualNotifications[index].actorDisplayName,
                    actorAvatarUrl: individualNotifications[index].actorAvatarUrl,
                    contentId: individualNotifications[index].contentId,
                    contentTitle: individualNotifications[index].contentTitle,
                    contentType: individualNotifications[index].contentType,
                    isRead: true,
                    createdAt: individualNotifications[index].createdAt,
                    unifiedData: individualNotifications[index].unifiedData
                )
            }
            
            // Update unread count locally
            unreadCount = max(0, unreadCount - 1)
            PushNotificationService.shared.setBadgeCount(unreadCount)
            
        } catch {
            print("❌ [NotificationService] Failed to mark individual notification as read: \(error)")
        }
    }
    
    /// Mark all notifications as read
    func markAllAsRead() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            // Get all unread notification IDs for this user
            struct UnreadRPCParams: Encodable {
                let p_user_id: UUID
                let p_limit: Int
                let p_offset: Int
                let p_show_only_follows: Bool
            }
            
            let unreadParams = UnreadRPCParams(
                p_user_id: userId,
                p_limit: 1000,
                p_offset: 0,
                p_show_only_follows: false
            )
            
            let unreadNotifications: [IndividualNotificationResult] = try await client
                .rpc("get_individual_notifications", params: unreadParams)
                .execute()
                .value
            
            let unreadIds = unreadNotifications.filter { !$0.isRead }.map { $0.id.uuidString }
            
            if !unreadIds.isEmpty {
                // Use the function that expects TEXT parameters
                let params: [String: String] = [
                    "p_notification_ids": unreadIds.joined(separator: ","),
                    "p_user_id": userId.uuidString
                ]
                
                try await client
                    .rpc("mark_notifications_read_by_ids", params: params)
                    .execute()
                
                print("✅ [NotificationService] Marked \(unreadIds.count) notifications as read")
            } else {
                print("✅ [NotificationService] No unread notifications to mark")
            }
            
            // Update local state - mark all notifications as read
            for i in 0..<individualNotifications.count {
                individualNotifications[i] = IndividualNotification(
                    id: individualNotifications[i].id,
                    type: individualNotifications[i].type,
                    message: individualNotifications[i].message,
                    actorId: individualNotifications[i].actorId,
                    actorDisplayName: individualNotifications[i].actorDisplayName,
                    actorAvatarUrl: individualNotifications[i].actorAvatarUrl,
                    contentId: individualNotifications[i].contentId,
                    contentTitle: individualNotifications[i].contentTitle,
                    contentType: individualNotifications[i].contentType,
                    isRead: true,
                    createdAt: individualNotifications[i].createdAt,
                    unifiedData: individualNotifications[i].unifiedData
                )
            }
            
            // Update unread count locally
            unreadCount = 0
            PushNotificationService.shared.setBadgeCount(0)
            
            print("✅ [NotificationService] Updated UI: marked all \(individualNotifications.count) notifications as read")
            
        } catch {
            print("❌ [NotificationService] Failed to mark all notifications as read: \(error)")
        }
    }
    
    /// Delete an individual notification
    func deleteIndividualNotification(_ notificationId: UUID) async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            let params: [String: String] = [
                "p_user_id": userId.uuidString,
                "p_notification_id": notificationId.uuidString
            ]
            
            try await client
                .rpc("delete_individual_notification", params: params)
                .execute()
            
            print("✅ [NotificationService] Deleted individual notification: \(notificationId)")
            
            // Refresh the notifications list
            await fetchIndividualNotifications(limit: 50, offset: 0, showOnlyFollows: false)
            
        } catch {
            print("❌ [NotificationService] Failed to delete individual notification: \(error)")
        }
    }
    
    /// Update notification type and message (for converting follow_request to follow)
    func updateNotificationType(from oldType: String, to newType: String, notificationId: UUID, newMessage: String? = nil) async throws {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            // Create update payload with proper Encodable struct
            struct NotificationUpdatePayload: Encodable {
                let type: String
                let message: String?
            }
            
            let updatePayload = NotificationUpdatePayload(type: newType, message: newMessage)
            
            // Update the notification type and message in the database
            try await client
                .from("notifications")
                .update(updatePayload)
                .eq("id", value: notificationId.uuidString)
                .eq("user_id", value: userId.uuidString)
                .execute()
            
            print("✅ [NotificationService] Updated notification \(notificationId) from \(oldType) to \(newType)")
            
        } catch {
            print("❌ [NotificationService] Failed to update notification type: \(error)")
            throw error
        }
    }
} 
