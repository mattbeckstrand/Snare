import Foundation

@MainActor
class SocialNotificationService: ObservableObject {
    static let shared = SocialNotificationService()
    
    private init() {}
    
    // MARK: - Social Interaction Notifications
    
    /// Send notification when someone likes a user's content
    func sendLikeNotification(
        to userId: String,
        from likerName: String,
        likerId: String? = nil,
        contentType: String, // "review", "discovery", "comment"
        contentId: String,
        commentId: String? = nil
    ) async {
        let title = "\(likerName) liked your \(contentType)"
        let body = "Tap to see what they liked"
        
        var data: [String: Any] = [
            "type": "like",
            "contentType": contentType,
            "contentId": contentId,
            "reviewId": contentId, // Map contentId to reviewId for deep linking
            "likerName": likerName
        ]
        
        if let likerId = likerId {
            data["likerId"] = likerId
        }
        
        if let commentId = commentId {
            data["commentId"] = commentId
        }
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "like",
            data: data
        )
    }
    
    /// Send notification when someone comments on a user's content
    func sendCommentNotification(
        to userId: String,
        from commenterName: String,
        commenterId: String? = nil,
        contentType: String, // "review", "discovery"
        contentId: String,
        commentId: String,
        commentContent: String
    ) async {
        let title = "\(commenterName) commented on your \(contentType)"
        let body = commentContent.count > 50 ? String(commentContent.prefix(50)) + "..." : commentContent
        
        var data: [String: Any] = [
            "type": "comment",
            "contentType": contentType,
            "contentId": contentId,
            "reviewId": contentId, // Map contentId to reviewId for deep linking
            "commentId": commentId,
            "commenterName": commenterName,
            "commentContent": commentContent
        ]
        
        if let commenterId = commenterId {
            data["commenterId"] = commenterId
        }
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "comment",
            data: data
        )
    }
    
    /// Send notification when someone follows a user
    func sendFollowNotification(
        to userId: String,
        from followerName: String,
        followerId: String
    ) async {
        print("🔔 [SocialNotificationService] sendFollowNotification called for user: \(userId)")
        let title = "\(followerName) started following you"
        let body = "Tap to see their profile"
        
        var data: [String: Any] = [
            "type": "follow",
            "followerId": followerId,
            "followerName": followerName
        ]
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "follow",
            data: data
        )
    }
    
    /// Send notification when someone sends a follow request to a private account
    func sendFollowRequestNotification(
        to userId: String,
        from requesterName: String,
        requesterId: String
    ) async {
        print("🔔 [SocialNotificationService] sendFollowRequestNotification called for user: \(userId)")
        let title = "\(requesterName) wants to follow you"
        let body = "Accept or decline their follow request"
        
        var data: [String: Any] = [
            "type": "follow_request",
            "requesterId": requesterId,
            "requesterName": requesterName
        ]
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "follow_request",
            data: data
        )
    }
    
    /// Send notification when someone reposts a user's content
    func sendRepostNotification(
        to userId: String,
        from reposterName: String,
        contentType: String, // "review", "discovery"
        contentId: String
    ) async {
        let title = "\(reposterName) reposted your \(contentType)"
        let body = "Your content is getting shared!"
        
        var data: [String: Any] = [
            "type": "repost",
            "contentType": contentType,
            "contentId": contentId,
            "reviewId": contentId, // Map contentId to reviewId for deep linking
            "reposterName": reposterName
        ]
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "repost",
            data: data
        )
    }
    
    /// Send notification when someone sends a direct message
    func sendMessageNotification(
        to userId: String,
        from senderName: String,
        messageContent: String,
        conversationId: String
    ) async {
        let title = "\(senderName) sent you a message"
        let body = messageContent.count > 50 ? String(messageContent.prefix(50)) + "..." : messageContent
        
        var data: [String: Any] = [
            "type": "message",
            "senderName": senderName,
            "messageContent": messageContent,
            "conversationId": conversationId
        ]
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "message",
            data: data
        )
    }
    
    /// Send notification when someone mentions a user in a comment
    func sendMentionNotification(
        to userId: String,
        from mentionerName: String,
        contentType: String,
        contentId: String,
        commentId: String,
        commentContent: String
    ) async {
        let title = "\(mentionerName) mentioned you in a comment"
        let body = commentContent.count > 50 ? String(commentContent.prefix(50)) + "..." : commentContent
        
        var data: [String: Any] = [
            "type": "mention",
            "contentType": contentType,
            "contentId": contentId,
            "reviewId": contentId, // Map contentId to reviewId for deep linking
            "commentId": commentId,
            "mentionerName": mentionerName,
            "commentContent": commentContent
        ]
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "mention",
            data: data
        )
    }
    
    // MARK: - Helper Methods
    
    /// Send push notification via Supabase
    private func sendNotificationToUser(
        userId: String,
        title: String,
        body: String,
        type: String,
        data: [String: Any]
    ) async {
        do {
            // First check if user has notifications enabled for this type
            let shouldSend = await checkNotificationPreference(userId: userId, type: type)
            guard shouldSend else {
                return
            }
            
            // Get current unread count for badge
            let unreadCount = await getUnreadNotificationCount(userId: userId)
            
            // Send the push notification
            try await SupabaseService.shared.sendPushNotification(
                userId: userId,
                title: title,
                body: body,
                type: type,
                data: data,
                badge: unreadCount + 1
            )
            
        } catch {
        }
    }
    
    /// Check if user has notifications enabled for this type
    private func checkNotificationPreference(userId: String, type: String) async -> Bool {
        do {
            let profile = try await SupabaseService.shared.fetchUserProfileAsync(userId: userId)
            guard let notificationSettings = profile.notification_settings else {
                return true // Default to enabled if no settings
            }
            
            switch type {
            case "like":
                return notificationSettings.likes ?? true
            case "comment":
                return notificationSettings.comments ?? true
            case "follow":
                return true // Always enabled for follows
            case "follow_request":
                return true // Always enabled for follow requests
            case "message":
                return notificationSettings.messages ?? true
            case "repost":
                return notificationSettings.likes ?? true // Use likes setting for reposts
            case "mention":
                return notificationSettings.comments ?? true
            default:
                return true
            }
        } catch {
            return true // Default to enabled on error
        }
    }
    
    /// Get current unread notification count for badge
    private func getUnreadNotificationCount(userId: String) async -> Int {
        do {
            let response = try await SupabaseService.shared.client
                .from("notifications")
                .select("id", head: true, count: .exact)
                .eq("user_id", value: userId)
                .eq("is_read", value: false)
                .execute()
            
            return response.count ?? 0
        } catch {
            return 0
        }
    }
} 