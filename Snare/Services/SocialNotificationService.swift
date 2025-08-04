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
        commentId: String? = nil,
        contentTitle: String? = nil,
        contentArtist: String? = nil
    ) async {
        let title = "New Like"
        let body: String
        
        if let title = contentTitle, let artist = contentArtist {
            body = "\(likerName) liked your \(contentType) of \"\(title)\" by \(artist)"
        } else {
            body = "\(likerName) liked your \(contentType)"
        }
        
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
        
        if let title = contentTitle {
            data["contentTitle"] = title
        }
        if let artist = contentArtist {
            data["contentArtist"] = artist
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
        commentContent: String,
        contentTitle: String? = nil,
        contentArtist: String? = nil
    ) async {
        let title = "New Comment"
        let body: String
        
        if let title = contentTitle, let artist = contentArtist {
            body = "\(commenterName) commented on your \(contentType) of \"\(title)\" by \(artist)"
        } else {
            body = "\(commenterName) commented on your \(contentType)"
        }
        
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
        
        if let title = contentTitle {
            data["contentTitle"] = title
        }
        if let artist = contentArtist {
            data["contentArtist"] = artist
        }
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "comment",
            data: data
        )
    }
    
    /// Send notification when someone replies to a user's comment
    func sendCommentReplyNotification(
        to userId: String,
        from replierName: String,
        replierId: String? = nil,
        contentType: String, // "review", "discovery"
        contentId: String,
        parentCommentId: String,
        replyCommentId: String,
        replyContent: String,
        contentTitle: String? = nil,
        contentArtist: String? = nil
    ) async {
        let title = "New Reply"
        let body = "\(replierName) replied to your comment"
        
        var data: [String: Any] = [
            "type": "comment_reply",
            "contentType": contentType,
            "contentId": parentCommentId, // Use parent comment ID for navigation
            "parentCommentId": parentCommentId,
            "replyCommentId": replyCommentId,
            "replierName": replierName,
            "replyContent": replyContent
        ]
        
        if let replierId = replierId {
            data["replierId"] = replierId
        }
        
        if let title = contentTitle {
            data["contentTitle"] = title
        }
        if let artist = contentArtist {
            data["contentArtist"] = artist
        }
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "comment_reply",
            data: data
        )
    }
    
    /// Send notification when someone follows a user
    func sendFollowNotification(
        to userId: String,
        from followerName: String,
        followerId: String
    ) async {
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
        contentId: String,
        contentTitle: String? = nil,
        contentArtist: String? = nil
    ) async {
        
        let title = "New Repost"
        let body: String
        
        if let title = contentTitle, let artist = contentArtist {
            body = "\(reposterName) reposted your \(contentType) of \"\(title)\" by \(artist)"
        } else {
            body = "\(reposterName) reposted your \(contentType)"
        }
        
        var data: [String: Any] = [
            "type": "repost",
            "contentType": contentType,
            "contentId": contentId,
            "reviewId": contentId, // Map contentId to reviewId for deep linking
            "reposterName": reposterName
        ]
        
        if let title = contentTitle {
            data["contentTitle"] = title
        }
        if let artist = contentArtist {
            data["contentArtist"] = artist
        }
        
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
            
            let result: Bool
            switch type {
            case "like":
                result = notificationSettings.likes ?? true
            case "comment":
                result = notificationSettings.comments ?? true
            case "follow":
                result = notificationSettings.follows ?? true
            case "follow_request":
                result = notificationSettings.follows ?? true
            case "message":
                result = notificationSettings.messages ?? true
            case "repost":
                result = notificationSettings.reposts ?? true
            case "mention":
                result = notificationSettings.mentions ?? true
            default:
                result = true
            }
            
            return result
            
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