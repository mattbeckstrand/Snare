import Foundation
import Supabase
import Realtime

@MainActor
class NotificationService: ObservableObject {
    static let shared = NotificationService()
    
    private let client: SupabaseClient
    @Published var notifications: [UserNotification] = []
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
    
    // MARK: - Notification Operations
    
    /// Fetch notifications for the current user
    func fetchNotifications(limit: Int = 50) async {
        isLoading = true
        error = nil
        
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            let response: [UserNotification] = try await client.database
                .from("notifications")
                .select()
                .eq("user_id", value: userId.uuidString)
                .order("created_at", ascending: false)
                .limit(limit)
                .execute()
                .value
            
            notifications = response
            unreadCount = response.filter { !$0.isRead }.count
            
        } catch {
            self.error = "Failed to fetch notifications: \(error.localizedDescription)"
        }
        
        isLoading = false
    }
    
    /// Mark a notification as read
    func markAsRead(_ notificationId: UUID) async {
        do {
            try await client.database
                .from("notifications")
                .update(["is_read": true])
                .eq("id", value: notificationId.uuidString)
                .execute()
            
            // Update local state
            if let index = notifications.firstIndex(where: { $0.id == notificationId }) {
                notifications[index].isRead = true
                unreadCount = max(0, unreadCount - 1)
            }
            
        } catch {
            self.error = "Failed to mark notification as read: \(error.localizedDescription)"
        }
    }
    
    /// Mark all notifications as read
    func markAllAsRead() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            try await client.database
                .from("notifications")
                .update(["is_read": true])
                .eq("user_id", value: userId.uuidString)
                .eq("is_read", value: false)
                .execute()
            
            // Update local state
            for index in notifications.indices {
                notifications[index].isRead = true
            }
            unreadCount = 0
            
        } catch {
            self.error = "Failed to mark all notifications as read: \(error.localizedDescription)"
        }
    }
    
    /// Delete a notification
    func deleteNotification(_ notificationId: UUID) async {
        do {
            try await client.database
                .from("notifications")
                .delete()
                .eq("id", value: notificationId.uuidString)
                .execute()
            
            // Update local state
            if let index = notifications.firstIndex(where: { $0.id == notificationId }) {
                let wasUnread = !notifications[index].isRead
                notifications.remove(at: index)
                if wasUnread {
                    unreadCount = max(0, unreadCount - 1)
                }
            }
            
        } catch {
            self.error = "Failed to delete notification: \(error.localizedDescription)"
        }
    }
    
    /// Clear all notifications
    func clearAllNotifications() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            try await client.database
                .from("notifications")
                .delete()
                .eq("user_id", value: userId.uuidString)
                .execute()
            
            // Update local state
            notifications.removeAll()
            unreadCount = 0
            
        } catch {
            self.error = "Failed to clear notifications: \(error.localizedDescription)"
        }
    }
    
    /// Get unread notification count
    func fetchUnreadCount() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            let response: [UserNotification] = try await client.database
                .from("notifications")
                .select("id")
                .eq("user_id", value: userId.uuidString)
                .eq("is_read", value: false)
                .execute()
                .value
            
            unreadCount = response.count
            
        } catch {
            self.error = "Failed to fetch unread count: \(error.localizedDescription)"
        }
    }
    
    /// Clean up expired notifications (call periodically)
    func cleanupExpiredNotifications() async {
        do {
            try await client.database
                .rpc("cleanup_expired_notifications")
                .execute()
        } catch {
            print("Failed to cleanup expired notifications: \(error.localizedDescription)")
        }
    }
    
    /// Subscribe to real-time notifications
    func subscribeToNotifications() {
        Task {
            do {
                let session = try await client.auth.session
                let userId = session.user.id

                // Connect to realtime
                client.realtime.connect()

                // Use only the string-based channel name for compatibility
                let channel = client.realtime.channel("realtime:public:notifications")

                channel.on(
                    "postgres_changes",
                    filter: ChannelFilter(
                        event: "INSERT",
                        schema: "public",
                        table: "notifications",
                        filter: "user_id=eq.\(userId.uuidString)"
                    )
                ) { [weak self] message in
                    // Try to handle both possible payload types
                    if let dict = message as? [String: Any],
                       let newData = dict["new"] as? [String: Any],
                       let payloadUserId = newData["user_id"] as? String,
                       payloadUserId == userId.uuidString {
                        Task { @MainActor in
                            await self?.fetchNotifications()
                        }
                    } else if let msg = message as? RealtimeMessage,
                              let newData = msg.payload["new"] as? [String: Any],
                              let payloadUserId = newData["user_id"] as? String,
                              payloadUserId == userId.uuidString {
                        Task { @MainActor in
                            await self?.fetchNotifications()
                        }
                    }
                }

                await channel.subscribe()
                realtimeChannel = channel
            } catch {
                print("Failed to subscribe to notifications: \(error.localizedDescription)")
            }
        }
    }
    
    /// Unsubscribe from real-time notifications
    func unsubscribeFromNotifications() {
        if let channel = realtimeChannel {
            channel.unsubscribe()
            realtimeChannel = nil
        }
    }
    
    func clearError() {
        error = nil
    }
}

// MARK: - Supporting Data Structures

struct UserNotification: Codable, Identifiable {
    let id: UUID
    let userId: UUID
    let type: NotificationType
    let title: String
    let message: String
    let data: NotificationData?
    var isRead: Bool
    let createdAt: Date
    let expiresAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case type
        case title
        case message
        case data
        case isRead = "is_read"
        case createdAt = "created_at"
        case expiresAt = "expires_at"
    }
}

enum NotificationType: String, Codable {
    case like = "like"
    case comment = "comment"
    case follow = "follow"
    case message = "message"
    case listeningActivity = "listening_activity"
    
    var icon: String {
        switch self {
        case .like:
            return "heart.fill"
        case .comment:
            return "message.fill"
        case .follow:
            return "person.badge.plus"
        case .message:
            return "envelope.fill"
        case .listeningActivity:
            return "music.note"
        }
    }
    
    var color: String {
        switch self {
        case .like:
            return "red"
        case .comment:
            return "blue"
        case .follow:
            return "green"
        case .message:
            return "purple"
        case .listeningActivity:
            return "orange"
        }
    }
}

struct NotificationData: Codable {
    let reviewId: String?
    let commentId: UUID?
    let likerId: UUID?
    let likerName: String?
    let commenterId: UUID?
    let commenterName: String?
    let reviewTitle: String?
    let reviewType: String?
    let commentContent: String?
    
    enum CodingKeys: String, CodingKey {
        case reviewId = "review_id"
        case commentId = "comment_id"
        case likerId = "liker_id"
        case likerName = "liker_name"
        case commenterId = "commenter_id"
        case commenterName = "commenter_name"
        case reviewTitle = "review_title"
        case reviewType = "review_type"
        case commentContent = "comment_content"
    }
} 