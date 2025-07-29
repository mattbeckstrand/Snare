import Foundation
import Supabase
import Realtime

@MainActor
class NotificationService: ObservableObject {
    static let shared = NotificationService()
    
    private let client: SupabaseClient
    @Published var notifications: [UserNotification] = []
    @Published var groupedNotifications: [GroupedNotification] = []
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
    func fetchNotifications() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            isLoading = true
            error = nil
            
            let fetchedNotifications: [UserNotification] = try await client
                .from("notifications")
                .select()
                .eq("user_id", value: userId.uuidString)
                .order("created_at", ascending: false)
                .execute()
                .value
            
            // Filter out self-likes and self-comments
            var filteredNotifications = fetchedNotifications.filter { notification in
                // For like notifications, check if the liker is the same as the current user
                if notification.type == .like {
                    if let likerId = notification.data?.likerId {
                        return likerId != userId
                    } else {
                        // If likerId is nil, we can't determine if it's a self-like, so keep it
                        // This handles old notifications that don't have likerId set
                        return true
                    }
                }
                // For comment notifications, check if the commenter is the same as the current user
                else if notification.type == .comment {
                    if let commenterId = notification.data?.commenterId {
                        return commenterId != userId
                    } else {
                        // If commenterId is nil, we can't determine if it's a self-comment, so keep it
                        // This handles old notifications that don't have commenterId set
                        return true
                    }
                }
                // Keep all other notification types
                return true
            }
            
            // Filter out notifications from blocked users
            filteredNotifications = await filterBlockedUsers(from: filteredNotifications, currentUserId: userId)
            
            // Filter out notifications from users who have blocked the current user
            filteredNotifications = await filterUsersWhoBlockedMe(from: filteredNotifications, currentUserId: userId)
            
            await MainActor.run {
                self.notifications = filteredNotifications
                self.unreadCount = filteredNotifications.filter { !$0.isRead }.count
                self.updateGroupedNotifications()
                // Sync badge count with PushNotificationService
                PushNotificationService.shared.setBadgeCount(self.unreadCount)
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch notifications: \(error.localizedDescription)"
                self.isLoading = false
            }
        }
    }
    
    /// Mark a specific notification as read
    func markAsRead(_ notificationId: UUID) async {
        do {
            try await client
                .from("notifications")
                .update(["is_read": true])
                .eq("id", value: notificationId.uuidString)
                .execute()
            
            // Update local state
            await MainActor.run {
                if let index = notifications.firstIndex(where: { $0.id == notificationId }) {
                    notifications[index].isRead = true
                    unreadCount = max(0, unreadCount - 1)
                    updateGroupedNotifications()
                    // Sync badge count with PushNotificationService
                    PushNotificationService.shared.setBadgeCount(unreadCount)
                }
            }
        } catch {
            print("Failed to mark notification as read: \(error)")
        }
    }
    
    /// Mark all notifications in a group as read
    func markGroupAsRead(_ groupKey: String) async {
        do {
            let group = groupedNotifications.first { $0.key == groupKey }
            guard let group = group else { return }
            
            // Mark all notifications in the group as read
            for notification in group.notifications {
                try await client
                    .from("notifications")
                    .update(["is_read": true])
                    .eq("id", value: notification.id.uuidString)
                    .execute()
            }
            
            // Update local state
            for notificationId in group.notifications.map({ $0.id }) {
                if let index = notifications.firstIndex(where: { $0.id == notificationId }) {
                    notifications[index].isRead = true
                }
            }
            
            // Update grouped notifications
            await groupNotifications()
            
            // Update unread count
            unreadCount = groupedNotifications.filter { !$0.isRead }.count
            
        } catch {
            self.error = "Failed to mark group as read: \(error.localizedDescription)"
        }
    }
    
    /// Mark all notifications as read
    func markAllAsRead() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            try await client
                .from("notifications")
                .update(["is_read": true])
                .eq("user_id", value: userId.uuidString)
                .execute()
            
            // Update local state
            await MainActor.run {
                for i in notifications.indices {
                    notifications[i].isRead = true
                }
                unreadCount = 0
                updateGroupedNotifications()
                // Sync badge count with PushNotificationService
                PushNotificationService.shared.setBadgeCount(0)
            }
        } catch {
            print("Failed to mark all notifications as read: \(error)")
        }
    }
    
    /// Delete a notification
    func deleteNotification(_ notificationId: UUID) async {
        do {
            try await client
                .from("notifications")
                .delete()
                .eq("id", value: notificationId.uuidString)
                .execute()
            
            // Update local state
            notifications.removeAll { $0.id == notificationId }
            
            // Update grouped notifications
            await groupNotifications()
            
        } catch {
            self.error = "Failed to delete notification: \(error.localizedDescription)"
        }
    }
    
    /// Delete all notifications in a group
    func deleteGroup(_ groupKey: String) async {
        do {
            let group = groupedNotifications.first { $0.key == groupKey }
            guard let group = group else { return }
            
            // Delete all notifications in the group
            for notification in group.notifications {
                try await client
                    .from("notifications")
                    .delete()
                    .eq("id", value: notification.id.uuidString)
                    .execute()
            }
            
            // Update local state
            for notificationId in group.notifications.map({ $0.id }) {
                notifications.removeAll { $0.id == notificationId }
            }
            
            // Update grouped notifications
            await groupNotifications()
            
            // Update unread count
            unreadCount = groupedNotifications.filter { !$0.isRead }.count
            
        } catch {
            self.error = "Failed to delete group: \(error.localizedDescription)"
        }
    }

    func deleteNotifications(forReviewId reviewId: String) async throws {
        
        try await client.database
            .from("notifications")
            .delete()
            .eq("data->>review_id", value: reviewId)
            .execute()
        
        // Refresh the local notifications after deletion
        await fetchNotifications()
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
            await MainActor.run {
                self.notifications.removeAll()
                self.unreadCount = 0
                self.groupedNotifications.removeAll()
                // Sync badge count with PushNotificationService
                PushNotificationService.shared.setBadgeCount(0)
            }
            
        } catch {
            self.error = "Failed to clear notifications: \(error.localizedDescription)"
        }
    }
    
    /// Clear invalid notifications (those with no valid data)
    func clearInvalidNotifications() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            // Get all notifications for the user
            let allNotifications: [UserNotification] = try await client
                .from("notifications")
                .select()
                .eq("user_id", value: userId.uuidString)
                .execute()
                .value
            
            // Find notifications with invalid data
            let invalidNotificationIds = allNotifications.compactMap { notification -> UUID? in
                // Check if notification has no valid data
                switch notification.type {
                case .like:
                    if let likerName = notification.data?.likerName, !likerName.isEmpty {
                        return nil // Valid notification
                    }
                case .comment:
                    if let commenterName = notification.data?.commenterName, !commenterName.isEmpty {
                        return nil // Valid notification
                    }
                case .follow:
                    if let followerName = notification.data?.followerName, !followerName.isEmpty {
                        return nil // Valid notification
                    }
                case .repost:
                    if let reposterName = notification.data?.reposterName, !reposterName.isEmpty {
                        return nil // Valid notification
                    }
                case .message, .listeningActivity:
                    if let commenterName = notification.data?.commenterName, !commenterName.isEmpty {
                        return nil // Valid notification
                    }
                }
                return notification.id // Invalid notification
            }
            
            // Delete invalid notifications
            for notificationId in invalidNotificationIds {
                try await client
                    .from("notifications")
                    .delete()
                    .eq("id", value: notificationId.uuidString)
                    .execute()
            }
            

            
            // Refresh notifications
            await fetchNotifications()
            
        } catch {
            self.error = "Failed to clear invalid notifications: \(error.localizedDescription)"
        }
    }
    
    /// Clear duplicate follow request notifications
    func clearDuplicateFollowRequests() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            // Get all follow notifications for the user
            let followNotifications: [UserNotification] = try await client
                .from("notifications")
                .select()
                .eq("user_id", value: userId.uuidString)
                .eq("type", value: "follow")
                .execute()
                .value
            
            // Group by follower ID and find duplicates
            var followerGroups: [UUID: [UserNotification]] = [:]
            
            for notification in followNotifications {
                if let followerId = notification.data?.followerId {
                    if followerGroups[followerId] == nil {
                        followerGroups[followerId] = []
                    }
                    followerGroups[followerId]?.append(notification)
                }
            }
            
            // Find notifications to delete (keep the most recent one for each follower)
            var notificationsToDelete: [UUID] = []
            
            for (followerId, notifications) in followerGroups {
                if notifications.count > 1 {
                    // Sort by creation date, keep the most recent
                    let sortedNotifications = notifications.sorted { $0.createdAt > $1.createdAt }
                    // Delete all except the most recent
                    let toDelete = Array(sortedNotifications.dropFirst())
                    notificationsToDelete.append(contentsOf: toDelete.map { $0.id })
                    

                }
            }
            
            // Delete duplicate notifications
            for notificationId in notificationsToDelete {
                try await client
                    .from("notifications")
                    .delete()
                    .eq("id", value: notificationId.uuidString)
                    .execute()
            }
            

            
            // Refresh notifications
            await fetchNotifications()
            
        } catch {
            self.error = "Failed to clear duplicate follow requests: \(error.localizedDescription)"
        }
    }
    
    /// Clear all notifications with missing user data (causing "Someone" notifications)
    func clearNotificationsWithMissingData() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            // Get all notifications for the user
            let allNotifications: [UserNotification] = try await client
                .from("notifications")
                .select()
                .eq("user_id", value: userId.uuidString)
                .execute()
                .value
            
            // Find notifications with missing user data
            var notificationsToDelete: [UUID] = []
            
            for notification in allNotifications {
                var shouldDelete = false
                
                switch notification.type {
                case .like:
                    // Check if liker name is missing or empty
                    if let likerName = notification.data?.likerName {
                        shouldDelete = likerName.isEmpty || likerName == "Someone"
                    } else {
                        shouldDelete = true
                    }
                case .comment:
                    // Check if commenter name is missing or empty
                    if let commenterName = notification.data?.commenterName {
                        shouldDelete = commenterName.isEmpty || commenterName == "Someone"
                    } else {
                        shouldDelete = true
                    }
                case .follow:
                    // Check if follower name is missing or empty
                    if let followerName = notification.data?.followerName {
                        shouldDelete = followerName.isEmpty || followerName == "Someone"
                    } else {
                        shouldDelete = true
                    }
                case .repost:
                    // Check if reposter name is missing or empty
                    if let reposterName = notification.data?.reposterName {
                        shouldDelete = reposterName.isEmpty || reposterName == "Someone"
                    } else {
                        shouldDelete = true
                    }
                case .message, .listeningActivity:
                    // For these types, check commenter name
                    if let commenterName = notification.data?.commenterName {
                        shouldDelete = commenterName.isEmpty || commenterName == "Someone"
                    } else {
                        shouldDelete = true
                    }
                }
                
                if shouldDelete {
                    notificationsToDelete.append(notification.id)

                }
            }
            
            // Delete notifications with missing data
            for notificationId in notificationsToDelete {
                try await client
                    .from("notifications")
                    .delete()
                    .eq("id", value: notificationId.uuidString)
                    .execute()
            }
            

            
            // Refresh notifications
            await fetchNotifications()
            
        } catch {
            self.error = "Failed to clear notifications with missing data: \(error.localizedDescription)"
        }
    }
    
    /// Get unread notification count
    func fetchUnreadCount() async {
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            let response: [UserNotification] = try await client
                .from("notifications")
                .select("id")
                .eq("user_id", value: userId.uuidString)
                .eq("is_read", value: false)
                .execute()
                .value
            
            // Update notifications and group them
            notifications = response
            
            // Automatically clean up notifications with missing data
            await clearNotificationsWithMissingData()
            
            await groupNotifications()
            
            // Count unread grouped notifications
            unreadCount = groupedNotifications.filter { !$0.isRead }.count
            
        } catch {
            self.error = "Failed to fetch unread count: \(error.localizedDescription)"
        }
    }
    
    /// Clean up expired notifications (call periodically)
    func cleanupExpiredNotifications() async {
        do {
            try await client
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
                print("🔔 [NotificationService] Failed to subscribe to notifications: \(error.localizedDescription)")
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

    func createNotification(
        userId: UUID,
        type: NotificationType,
        title: String,
        message: String,
        data: NotificationData?,
        expiresAt: Date? = nil
    ) async throws -> UUID {
        let notificationId = UUID()
        let now = Date()
        let expires = expiresAt ?? now.addingTimeInterval(60 * 60 * 24 * 30) // default: 30 days

        let dataString = data != nil ? (try? JSONEncoder().encode(data!).toJSONString()) ?? "{}" : "{}"
        let notification = NotificationInsert(
            id: notificationId.uuidString,
            user_id: userId.uuidString,
            type: type.rawValue,
            title: title,
            message: message,
            data: dataString,
            is_read: false,
            created_at: now.iso8601,
            expires_at: expires.iso8601
        )
        try await client
            .from("notifications")
            .insert([notification])
            .execute()
        
        // Send push notification if user has device tokens
        Task {
            await sendPushNotificationForNotification(
                userId: userId,
                type: type,
                title: title,
                message: message,
                data: data,
                notificationId: notificationId
            )
        }
        
        return notificationId
    }
    
    // MARK: - Block Filtering
    
    /// Filter out notifications from users that the current user has blocked
    private func filterBlockedUsers(from notifications: [UserNotification], currentUserId: UUID) async -> [UserNotification] {
        var filteredNotifications = notifications
        
        // Get all users that the current user has blocked
        do {
            let blockedProfiles = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedProfiles.compactMap { UUID(uuidString: $0.id) })
            
            // Filter out notifications from blocked users
            filteredNotifications = notifications.filter { notification in
                var shouldFilter = false
                
                switch notification.type {
                case .like:
                    if let likerId = notification.data?.likerId {
                        shouldFilter = blockedUserIds.contains(likerId)
                    }
                case .comment:
                    if let commenterId = notification.data?.commenterId {
                        shouldFilter = blockedUserIds.contains(commenterId)
                    }
                case .follow:
                    if let followerId = notification.data?.followerId {
                        shouldFilter = blockedUserIds.contains(followerId)
                    }
                case .repost:
                    if let reposterId = notification.data?.reposterId {
                        shouldFilter = blockedUserIds.contains(reposterId)
                    }
                case .message, .listeningActivity:
                    if let commenterId = notification.data?.commenterId {
                        shouldFilter = blockedUserIds.contains(commenterId)
                    }
                }
                
                return !shouldFilter
            }
        } catch {
            print("[NotificationService] Error filtering blocked users: \(error)")
            // If filtering fails, return original notifications
            return notifications
        }
        
        return filteredNotifications
    }
    
    /// Filter out notifications from users who have blocked the current user
    private func filterUsersWhoBlockedMe(from notifications: [UserNotification], currentUserId: UUID) async -> [UserNotification] {
        var filteredNotifications = notifications
        
        // Get all users who have blocked the current user
        do {
            let usersWhoBlockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentUserId)
            let usersWhoBlockedMeSet = Set(usersWhoBlockedMe)
            
            // Filter out notifications from users who have blocked the current user
            filteredNotifications = notifications.filter { notification in
                var shouldFilter = false
                
                switch notification.type {
                case .like:
                    if let likerId = notification.data?.likerId {
                        shouldFilter = usersWhoBlockedMeSet.contains(likerId)
                    }
                case .comment:
                    if let commenterId = notification.data?.commenterId {
                        shouldFilter = usersWhoBlockedMeSet.contains(commenterId)
                    }
                case .follow:
                    if let followerId = notification.data?.followerId {
                        shouldFilter = usersWhoBlockedMeSet.contains(followerId)
                    }
                case .repost:
                    if let reposterId = notification.data?.reposterId {
                        shouldFilter = usersWhoBlockedMeSet.contains(reposterId)
                    }
                case .message, .listeningActivity:
                    if let commenterId = notification.data?.commenterId {
                        shouldFilter = usersWhoBlockedMeSet.contains(commenterId)
                    }
                }
                
                return !shouldFilter
            }
        } catch {
            print("[NotificationService] Error filtering users who blocked me: \(error)")
            // If filtering fails, return original notifications
            return notifications
        }
        
        return filteredNotifications
    }
    
    /// Send push notification for a notification
    private func sendPushNotificationForNotification(
        userId: UUID,
        type: NotificationType,
        title: String,
        message: String,
        data: NotificationData?,
        notificationId: UUID
    ) async {
        do {
            // Get current unread count for badge
            let unreadCount = await getUnreadNotificationCount(userId: userId.uuidString)
            
            // Convert NotificationData to dictionary for push notification
            var pushData: [String: Any] = [
                "notification_id": notificationId.uuidString,
                "type": type.rawValue
            ]
            
            // Add relevant data based on notification type
            if let data = data {
                if let reviewId = data.reviewId {
                    pushData["review_id"] = reviewId
                }
                if let commentId = data.commentId {
                    pushData["comment_id"] = commentId.uuidString
                }
                if let likerId = data.likerId {
                    pushData["liker_id"] = likerId.uuidString
                }
                if let likerName = data.likerName {
                    pushData["liker_name"] = likerName
                }
                if let likerAvatarUrl = data.likerAvatarUrl {
                    pushData["liker_avatar_url"] = likerAvatarUrl
                }
                if let commenterId = data.commenterId {
                    pushData["commenter_id"] = commenterId.uuidString
                }
                if let commenterName = data.commenterName {
                    pushData["commenter_name"] = commenterName
                }
                if let commenterAvatarUrl = data.commenterAvatarUrl {
                    pushData["commenter_avatar_url"] = commenterAvatarUrl
                }
                if let reviewTitle = data.reviewTitle {
                    pushData["review_title"] = reviewTitle
                }
                if let reviewType = data.reviewType {
                    pushData["review_type"] = reviewType
                }
                if let commentContent = data.commentContent {
                    pushData["comment_content"] = commentContent
                }
                if let followerId = data.followerId {
                    pushData["follower_id"] = followerId.uuidString
                }
                if let followerName = data.followerName {
                    pushData["follower_name"] = followerName
                }
                if let followerAvatarUrl = data.followerAvatarUrl {
                    pushData["follower_avatar_url"] = followerAvatarUrl
                }
                if let reposterId = data.reposterId {
                    pushData["reposter_id"] = reposterId.uuidString
                }
                if let reposterName = data.reposterName {
                    pushData["reposter_name"] = reposterName
                }
                if let reposterAvatarUrl = data.reposterAvatarUrl {
                    pushData["reposter_avatar_url"] = reposterAvatarUrl
                }
                if let contentId = data.contentId {
                    pushData["content_id"] = contentId.uuidString
                }
                if let contentType = data.contentType {
                    pushData["content_type"] = contentType
                }
                if let contentTitle = data.contentTitle {
                    pushData["content_title"] = contentTitle
                }
            }
            
            print("🔔 [NotificationService] Sending push notification to user \(userId.uuidString)")
            print("🔔 [NotificationService] Title: \(title)")
            print("🔔 [NotificationService] Message: \(message)")
            print("🔔 [NotificationService] Badge: \(unreadCount + 1)")
            
            // Send push notification
            try await SupabaseService.shared.sendPushNotification(
                userId: userId.uuidString,
                title: title,
                body: message,
                type: type.rawValue,
                data: pushData,
                badge: unreadCount + 1
            )
            
            print("✅ [NotificationService] Push notification sent successfully")
            
        } catch {
            print("❌ [NotificationService] Failed to send push notification: \(error.localizedDescription)")
            print("❌ [NotificationService] Error details: \(error)")
        }
    }
    
    /// Get current unread notification count for badge
    private func getUnreadNotificationCount(userId: String) async -> Int {
        do {
            let response = try await client
                .from("notifications")
                .select("id", head: true, count: .exact)
                .eq("user_id", value: userId)
                .eq("is_read", value: false)
                .execute()
            
            return response.count ?? 0
        } catch {
            print("❌ [NotificationService] Failed to get unread count: \(error)")
            return 0
        }
    }
    
    /// Update grouped notifications (synchronous wrapper for groupNotifications)
    private func updateGroupedNotifications() {
        Task {
            await groupNotifications()
        }
    }
    
    /// Group notifications by type and target (review/comment)
    private func groupNotifications() async {
        var groupedDict: [String: GroupedNotification] = [:]
        
        // Filter out notifications with missing user data before grouping
        let validNotifications = notifications.filter { notification in
            switch notification.type {
            case .like:
                return notification.data?.likerName?.isEmpty == false && notification.data?.likerName != "Someone"
            case .comment:
                return notification.data?.commenterName?.isEmpty == false && notification.data?.commenterName != "Someone"
            case .follow:
                return notification.data?.followerName?.isEmpty == false && notification.data?.followerName != "Someone"
            case .repost:
                return notification.data?.reposterName?.isEmpty == false && notification.data?.reposterName != "Someone"
            case .message, .listeningActivity:
                return notification.data?.commenterName?.isEmpty == false && notification.data?.commenterName != "Someone"
            }
        }
        
        for notification in validNotifications {
            let groupKey = createGroupKey(for: notification)
            
            if var existingGroup = groupedDict[groupKey] {
                // Mutate a copy, then reassign
                existingGroup.notifications.append(notification)
                existingGroup.count += 1
                existingGroup.latestNotification = notification
                existingGroup.isRead = existingGroup.isRead && notification.isRead
                groupedDict[groupKey] = existingGroup
            } else {
                // Create new group
                let groupedNotification = GroupedNotification(
                    key: groupKey,
                    type: notification.type,
                    notifications: [notification],
                    count: 1,
                    latestNotification: notification,
                    isRead: notification.isRead,
                    createdAt: notification.createdAt
                )
                groupedDict[groupKey] = groupedNotification
            }
        }
        
        // Convert to array and sort by time (most recent first)
        groupedNotifications = Array(groupedDict.values).sorted { lhs, rhs in
            return lhs.createdAt > rhs.createdAt
        }
        
        // Update unread count based on grouped notifications
        unreadCount = groupedNotifications.filter { !$0.isRead }.count
    }
    
    /// Create a unique key for grouping notifications
    private func createGroupKey(for notification: UserNotification) -> String {
        switch notification.type {
        case .like:
            if let commentId = notification.data?.commentId {
                return "like_comment_\(commentId.uuidString)"
            } else if let reviewId = notification.data?.reviewId {
                return "like_review_\(reviewId)"
            }
        case .comment:
            if let commentId = notification.data?.commentId {
                return "comment_reply_\(commentId.uuidString)"
            } else if let reviewId = notification.data?.reviewId {
                return "comment_review_\(reviewId)"
            }
        case .follow:
            if let followerId = notification.data?.followerId {
                return "follow_\(followerId.uuidString)"
            }
        case .repost:
            if let contentId = notification.data?.contentId {
                return "repost_\(contentId.uuidString)"
            }
        case .message, .listeningActivity:
            break
        }
        
        // Fallback: use notification ID for unique notifications
        return "unique_\(notification.id.uuidString)"
    }
    
    /// Get display names for grouped notifications (up to 3 most recent)
    func getDisplayNames(for groupedNotification: GroupedNotification) -> String {
        let notifications = groupedNotification.notifications.sorted { $0.createdAt > $1.createdAt }
        
        switch groupedNotification.type {
        case .like:
            // Deduplicate by likerId to prevent same user appearing multiple times
            let uniqueLikers = notifications.compactMap { notification -> (String, UUID)? in
                guard let likerName = notification.data?.likerName,
                      !likerName.isEmpty,
                      let likerId = notification.data?.likerId else { return nil }
                return (likerName, likerId)
            }
            
            // Remove duplicates based on likerId, keeping the most recent occurrence
            var seenIds = Set<UUID>()
            let deduplicatedLikers = uniqueLikers.compactMap { (name, id) -> String? in
                if seenIds.contains(id) {
                    return nil
                } else {
                    seenIds.insert(id)
                    return name
                }
            }.prefix(3)
            
            if deduplicatedLikers.isEmpty {
                return "Someone"
            } else if deduplicatedLikers.count == 1 {
                return deduplicatedLikers.first!
            } else if deduplicatedLikers.count == 2 {
                return "\(deduplicatedLikers[0]) and \(deduplicatedLikers[1])"
            } else if deduplicatedLikers.count == 3 {
                return "\(deduplicatedLikers[0]), \(deduplicatedLikers[1]), and \(deduplicatedLikers[2])"
            } else {
                return "\(deduplicatedLikers.count) people"
            }
            
        case .comment:
            // Deduplicate by commenterId to prevent same user appearing multiple times
            let uniqueCommenters = notifications.compactMap { notification -> (String, UUID)? in
                guard let commenterName = notification.data?.commenterName,
                      !commenterName.isEmpty,
                      let commenterId = notification.data?.commenterId else { return nil }
                return (commenterName, commenterId)
            }
            
            // Remove duplicates based on commenterId, keeping the most recent occurrence
            var seenIds = Set<UUID>()
            let deduplicatedCommenters = uniqueCommenters.compactMap { (name, id) -> String? in
                if seenIds.contains(id) {
                    return nil
                } else {
                    seenIds.insert(id)
                    return name
                }
            }.prefix(3)
            
            if deduplicatedCommenters.isEmpty {
                return "Someone"
            } else if deduplicatedCommenters.count == 1 {
                return deduplicatedCommenters.first!
            } else if deduplicatedCommenters.count == 2 {
                return "\(deduplicatedCommenters[0]) and \(deduplicatedCommenters[1])"
            } else if deduplicatedCommenters.count == 3 {
                return "\(deduplicatedCommenters[0]), \(deduplicatedCommenters[1]), and \(deduplicatedCommenters[2])"
            } else {
                return "\(deduplicatedCommenters.count) people"
            }
            
        case .follow:
            // Deduplicate by followerId to prevent same user appearing multiple times
            let uniqueFollowers = notifications.compactMap { notification -> (String, UUID)? in
                guard let followerId = notification.data?.followerId else { return nil }
                
                // If we have a valid follower name, use it
                if let followerName = notification.data?.followerName, !followerName.isEmpty {
                    return (followerName, followerId)
                }
                
                // If no valid name, skip this notification (it will be cleaned up)
                return nil
            }
            
            // Remove duplicates based on followerId, keeping the most recent occurrence
            var seenIds = Set<UUID>()
            let deduplicatedFollowers = uniqueFollowers.compactMap { (name, id) -> String? in
                if seenIds.contains(id) {
                    return nil
                } else {
                    seenIds.insert(id)
                    return name
                }
            }.prefix(3)
            
            if deduplicatedFollowers.isEmpty {
                return "Someone"
            } else if deduplicatedFollowers.count == 1 {
                return deduplicatedFollowers.first!
            } else if deduplicatedFollowers.count == 2 {
                return "\(deduplicatedFollowers[0]) and \(deduplicatedFollowers[1])"
            } else if deduplicatedFollowers.count == 3 {
                return "\(deduplicatedFollowers[0]), \(deduplicatedFollowers[1]), and \(deduplicatedFollowers[2])"
            } else {
                return "\(deduplicatedFollowers.count) people"
            }
            
        case .repost:
            // Deduplicate by reposterId to prevent same user appearing multiple times
            let uniqueReposters = notifications.compactMap { notification -> (String, UUID)? in
                guard let reposterName = notification.data?.reposterName,
                      !reposterName.isEmpty,
                      let reposterId = notification.data?.reposterId else { return nil }
                return (reposterName, reposterId)
            }
            
            // Remove duplicates based on reposterId, keeping the most recent occurrence
            var seenIds = Set<UUID>()
            let deduplicatedReposters = uniqueReposters.compactMap { (name, id) -> String? in
                if seenIds.contains(id) {
                    return nil
                } else {
                    seenIds.insert(id)
                    return name
                }
            }.prefix(3)
            
            if deduplicatedReposters.isEmpty {
                return "Someone"
            } else if deduplicatedReposters.count == 1 {
                return deduplicatedReposters.first!
            } else if deduplicatedReposters.count == 2 {
                return "\(deduplicatedReposters[0]) and \(deduplicatedReposters[1])"
            } else if deduplicatedReposters.count == 3 {
                return "\(deduplicatedReposters[0]), \(deduplicatedReposters[1]), and \(deduplicatedReposters[2])"
            } else {
                return "\(deduplicatedReposters.count) people"
            }
            
        case .message, .listeningActivity:
            let name = groupedNotification.latestNotification?.data?.commenterName
            return name?.isEmpty == false ? name! : "Someone"
        }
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
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(UUID.self, forKey: .id)
        userId = try container.decode(UUID.self, forKey: .userId)
        type = try container.decode(NotificationType.self, forKey: .type)
        title = try container.decode(String.self, forKey: .title)
        message = try container.decode(String.self, forKey: .message)
        isRead = try container.decode(Bool.self, forKey: .isRead)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        expiresAt = try container.decode(Date.self, forKey: .expiresAt)
        
        // Handle data field which can be JSONB or null
        if let dataValue = try? container.decode(NotificationData.self, forKey: .data) {
            data = dataValue
        } else {
            data = nil
        }
    }
    
    // Add memberwise initializer
    init(
        id: UUID,
        userId: UUID,
        type: NotificationType,
        title: String,
        message: String,
        data: NotificationData?,
        isRead: Bool,
        createdAt: Date,
        expiresAt: Date
    ) {
        self.id = id
        self.userId = userId
        self.type = type
        self.title = title
        self.message = message
        self.data = data
        self.isRead = isRead
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }
}

enum NotificationType: String, Codable {
    case like = "like"
    case comment = "comment"
    case follow = "follow"
    case repost = "repost"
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
        case .repost:
            return "arrow.triangle.2.circlepath"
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
        case .repost:
            return "blue"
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
    let likerAvatarUrl: String?
    let commenterId: UUID?
    let commenterName: String?
    let commenterAvatarUrl: String?
    let reviewTitle: String?
    let reviewType: String?
    let commentContent: String?
    let followerId: UUID?
    let followerName: String?
    let followerAvatarUrl: String?
    let reposterId: UUID?
    let reposterName: String?
    let reposterAvatarUrl: String?
    let contentId: UUID?
    let contentType: String?
    let contentTitle: String?
    
    enum CodingKeys: String, CodingKey {
        case reviewId = "review_id"
        case commentId = "comment_id"
        case likerId = "liker_id"
        case likerName = "liker_name"
        case likerAvatarUrl = "liker_avatar_url"
        case commenterId = "commenter_id"
        case commenterName = "commenter_name"
        case commenterAvatarUrl = "commenter_avatar_url"
        case reviewTitle = "review_title"
        case reviewType = "review_type"
        case commentContent = "comment_content"
        case followerId = "follower_id"
        case followerName = "follower_name"
        case followerAvatarUrl = "follower_avatar_url"
        case reposterId = "reposter_id"
        case reposterName = "reposter_name"
        case reposterAvatarUrl = "reposter_avatar_url"
        case contentId = "content_id"
        case contentType = "content_type"
        case contentTitle = "content_title"
    }
    
    var description: String {
        return "NotificationData(reviewId: \(reviewId ?? "nil"), commentId: \(commentId?.uuidString ?? "nil"), likerId: \(likerId?.uuidString ?? "nil"), commenterId: \(commenterId?.uuidString ?? "nil"), followerId: \(followerId?.uuidString ?? "nil"), reposterId: \(reposterId?.uuidString ?? "nil"), reviewTitle: \(reviewTitle ?? "nil"))"
    }
    
    init(
        reviewId: String? = nil,
        commentId: UUID? = nil,
        likerId: UUID? = nil,
        likerName: String? = nil,
        likerAvatarUrl: String? = nil,
        commenterId: UUID? = nil,
        commenterName: String? = nil,
        commenterAvatarUrl: String? = nil,
        reviewTitle: String? = nil,
        reviewType: String? = nil,
        commentContent: String? = nil,
        followerId: UUID? = nil,
        followerName: String? = nil,
        followerAvatarUrl: String? = nil,
        reposterId: UUID? = nil,
        reposterName: String? = nil,
        reposterAvatarUrl: String? = nil,
        contentId: UUID? = nil,
        contentType: String? = nil,
        contentTitle: String? = nil
    ) {
        self.reviewId = reviewId
        self.commentId = commentId
        self.likerId = likerId
        self.likerName = likerName
        self.likerAvatarUrl = likerAvatarUrl
        self.commenterId = commenterId
        self.commenterName = commenterName
        self.commenterAvatarUrl = commenterAvatarUrl
        self.reviewTitle = reviewTitle
        self.reviewType = reviewType
        self.commentContent = commentContent
        self.followerId = followerId
        self.followerName = followerName
        self.followerAvatarUrl = followerAvatarUrl
        self.reposterId = reposterId
        self.reposterName = reposterName
        self.reposterAvatarUrl = reposterAvatarUrl
        self.contentId = contentId
        self.contentType = contentType
        self.contentTitle = contentTitle
    }
} 

extension Data {
    func toJSONString() -> String? {
        String(data: self, encoding: .utf8)
    }
} 

struct NotificationInsert: Encodable {
    let id: String
    let user_id: String
    let type: String
    let title: String
    let message: String
    let data: String
    let is_read: Bool
    let created_at: String
    let expires_at: String
} 

struct GroupedNotification: Identifiable, Codable {
    let id = UUID() // Unique identifier for the grouped item
    let key: String
    let type: NotificationType
    var notifications: [UserNotification]
    var count: Int
    var latestNotification: UserNotification?
    var isRead: Bool
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case key
        case type
        case notifications
        case count
        case latestNotification
        case isRead = "is_read"
        case createdAt = "created_at"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        key = try container.decode(String.self, forKey: .key)
        type = try container.decode(NotificationType.self, forKey: .type)
        notifications = try container.decode([UserNotification].self, forKey: .notifications)
        count = try container.decode(Int.self, forKey: .count)
        latestNotification = try container.decode(UserNotification.self, forKey: .latestNotification)
        isRead = try container.decode(Bool.self, forKey: .isRead)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
    
    init(key: String, type: NotificationType, notifications: [UserNotification], count: Int, latestNotification: UserNotification?, isRead: Bool, createdAt: Date) {
        self.key = key
        self.type = type
        self.notifications = notifications
        self.count = count
        self.latestNotification = latestNotification
        self.isRead = isRead
        self.createdAt = createdAt
    }
} 