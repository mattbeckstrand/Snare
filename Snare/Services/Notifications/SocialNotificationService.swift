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
        contentArtist: String? = nil,
        parentType: String? = nil, // when liking a comment, provide parent entity type ("review"|"discovery")
        parentId: String? = nil    // when liking a comment, provide the parent entity id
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

        // Map parent context appropriately
        if contentType == "review" {
            // contentId is the review id in this case
            data["reviewId"] = contentId
        } else if contentType == "discovery" {
            data["discoveryId"] = contentId
        } else if contentType == "comment" {
            // For a comment like, include the parent context for robust deep linking
            if let parentType = parentType, let parentId = parentId {
                data["parentType"] = parentType
                data["parentId"] = parentId
                if parentType == "review" {
                    data["reviewId"] = parentId
                } else if parentType == "discovery" {
                    data["discoveryId"] = parentId
                }
            }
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
        let title = "New Comment"
        let body = "\(replierName) commented on your comment"
        
        // Normalize reply payloads so the content is the reply comment itself
        var data: [String: Any] = [
            "type": "comment",
            // Use comment content type so consumers route to comment detail
            "contentType": "comment",
            // The newly created reply comment id should be the primary content id
            "contentId": replyCommentId,
            // Keep explicit commentId field for consumers that look for it
            "commentId": replyCommentId,
            "commentContent": replyContent,
            "commenterName": replierName,
            // Provide parent context for deep linking
            "parentId": contentId,
            "parentType": contentType
        ]

        // Also include legacy parent entity keys for backward compatibility
        if contentType == "review" {
            data["reviewId"] = contentId
        } else if contentType == "discovery" {
            data["discoveryId"] = contentId
        }
        
        if let replierId = replierId {
            data["commenterId"] = replierId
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

        // Provide parent info for comment_detail navigation
        data["parentId"] = contentId
        data["parentType"] = contentType
        
        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: "mention",
            data: data
        )
    }
    
    // MARK: - Helper Methods
    
    /// Notify a user that a scenario's results are available
    func sendScenarioResultsNotification(
        to userId: String,
        scenarioId: String,
        scenarioTitle: String
    ) async {
        let title = "SongDrop ended"
        let body = "Results are posted."
        let type = "scenario_results"

        var data: [String: Any] = [
            "type": type,
            "contentType": "scenario",
            "contentId": scenarioId,
            "scenarioId": scenarioId,
            "scenarioTitle": scenarioTitle
        ]

        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: type,
            data: data
        )
    }

    /// Notify a user that their submission won a scenario
    func sendScenarioWinnerNotification(
        to userId: String,
        scenarioId: String
    ) async {
        let title = "You won!"
        let body = "Your song won this SongDrop."
        let type = "scenario_winner"

        let data: [String: Any] = [
            "type": type,
            "contentType": "scenario",
            "contentId": scenarioId,
            "scenarioId": scenarioId
        ]

        await sendNotificationToUser(
            userId: userId,
            title: title,
            body: body,
            type: type,
            data: data
        )
    }

    /// Notify friends of a new user scenario post
    func sendNewScenarioPostNotification(
        to userIds: [String],
        ownerName: String,
        scenarioId: String
    ) async {
        let title = "New Scenario Post"
        let body = "\(ownerName) started a new scenario. Add your song!"
        let type = "scenario_results" // reuse category for now; can add a dedicated type later
        let data: [String: Any] = [
            "type": type,
            "contentType": "scenario",
            "contentId": scenarioId,
            "scenarioId": scenarioId
        ]
        for uid in userIds {
            await sendNotificationToUser(
                userId: uid,
                title: title,
                body: body,
                type: type,
                data: data
            )
        }
    }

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
                print("[Push] Skipping send: userId=\(userId.prefix(8)) type=\(type) preference=off")
                return
            }
            
            // Get current unread count for badge
            let unreadCount = await getUnreadNotificationCount(userId: userId)
            
            // Create database notification record
            await createDatabaseNotification(
                userId: userId,
                title: title,
                body: body,
                type: type,
                data: data
            )
            
            // Send the push notification
            do {
                try await SupabaseService.shared.sendPushNotification(
                    userId: userId,
                    title: title,
                    body: body,
                    type: type,
                    data: data,
                    badge: unreadCount + 1
                )
                print("[Push] Sent type=\(type) to userId=\(userId.prefix(8)) badge=\(unreadCount + 1)")
            } catch {
                print("[Push][Error] send failed type=\(type) userId=\(userId.prefix(8)) error=\(error.localizedDescription)")
                throw error
            }
            
        } catch {
            // Handle error silently
            print("[Push][Error] outer failure type=\(type) userId=\(userId.prefix(8)) error=\(error.localizedDescription)")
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
            case "comment_reply":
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
    
    /// Create database notification record
    private func createDatabaseNotification(
        userId: String,
        title: String,
        body: String,
        type: String,
        data: [String: Any]
    ) async {
        do {
            // Extract relevant data for the notification
            let actorId = data["likerId"] as? String ?? 
                         data["commenterId"] as? String ?? 
                         data["replierId"] as? String ?? 
                         data["followerId"] as? String ?? 
                         data["actorId"] as? String ?? ""
            
            let contentId = data["contentId"] as? String ?? 
                           data["reviewId"] as? String ?? 
                           data["discoveryId"] as? String ?? 
                           data["commentId"] as? String ?? 
                           data["parentCommentId"] as? String
            
            let contentType = data["contentType"] as? String
            
            let contentTitle = data["contentTitle"] as? String
            
            // Fetch actor's avatar URL
            var actorAvatarUrl: String? = nil
            if !actorId.isEmpty {
                let profiles: [Profile] = try await SupabaseService.shared.client
                    .from("profiles")
                    .select("avatar_url")
                    .eq("id", value: actorId)
                    .execute()
                    .value
                
                actorAvatarUrl = profiles.first?.avatar_url
            }
            
            // Create notification record using a proper struct
            struct NotificationInsert: Codable {
                let user_id: String
                let type: String
                let title: String
                let message: String
                let actor_id: String
                let actor_avatar_url: String?
                let content_id: String?
                let content_type: String?
                let content_title: String?
                let is_read: Bool
                let unified_data: [String: String]?
            }
            
            // Convert data to [String: String] for unified_data
            let unifiedData = data.compactMapValues { value in
                if let stringValue = value as? String {
                    return stringValue
                } else if let intValue = value as? Int {
                    return String(intValue)
                } else if let boolValue = value as? Bool {
                    return String(boolValue)
                }
                return nil
            }
            
            let notificationData = NotificationInsert(
                user_id: userId,
                type: type,
                title: title,
                message: body,
                actor_id: actorId,
                actor_avatar_url: actorAvatarUrl,
                content_id: contentId,
                content_type: contentType,
                content_title: contentTitle,
                is_read: false,
                unified_data: unifiedData
            )
            
            // Insert into database
            try await SupabaseService.shared.client
                .from("notifications")
                .insert(notificationData)
                .execute()
            
        } catch {
            // Handle error silently
        }
    }
} 