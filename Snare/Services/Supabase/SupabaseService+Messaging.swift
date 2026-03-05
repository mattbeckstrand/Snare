import Foundation
import Supabase
import Realtime

// MARK: - Messaging

@MainActor
extension SupabaseService {

    // MARK: - Conversations & Direct Messages

    func fetchConversations() async throws -> [Conversation] {
        guard let userId = authService.session?.user.id.uuidString else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        print("[SupabaseService][DM] fetchConversations via SDK for user=\(userId.prefix(8))")
        let conversations: [Conversation] = try await self.client.database
            .from("conversations")
            .select("id, participantIds:participant_ids, updatedAt:updated_at")
            .contains("participant_ids", value: [userId])
            .order("updated_at", ascending: false)
            .execute()
            .value
        print("[SupabaseService][DM] fetchConversations count=\(conversations.count)")
        return conversations
    }

    func fetchDirectMessages(conversationID: String) async throws -> [DirectMessage] {
        print("[SupabaseService][DM] fetchDirectMessages via SDK convo=\(conversationID.prefix(8))")
        let messages: [DirectMessage] = try await self.client.database
            .from("direct_messages")
            .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
            .eq("conversation_id", value: conversationID)
            .order("timestamp", ascending: true)
            .execute()
            .value
        print("[SupabaseService][DM] fetchDirectMessages count=\(messages.count)")
        return messages
    }

    /// Fetch direct messages with pagination support. Returns messages in ascending (oldest->newest) order.
    func fetchDirectMessages(conversationID: String, limit: Int, before: Date? = nil) async throws -> [DirectMessage] {
        print("[SupabaseService][DM] fetchDirectMessages paged convo=\(conversationID.prefix(8)) limit=\(limit) before=\(before?.iso8601String ?? "nil")")
        var query = self.client.database
            .from("direct_messages")
            .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
            .eq("conversation_id", value: conversationID)

        if let before = before {
            query = query.lt("timestamp", value: before.iso8601String)
        }

        let rowsQuery = query
            .order("timestamp", ascending: false)
            .limit(limit)

        var messages: [DirectMessage] = try await rowsQuery.execute().value
        // Reverse to chronological ascending for UI
        messages.reverse()
        print("[SupabaseService][DM] fetchDirectMessages paged count=\(messages.count)")
        return messages
    }

    func createOrGetConversation(withUserID otherUserID: String) async throws -> Conversation {
        guard let session = AuthService.shared.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        // Helper: flexible ISO8601 decoder (with/without fractional seconds)
        func makeConversationDecoder() -> JSONDecoder {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            decoder.dateDecodingStrategy = .custom { decoder in
                let container = try decoder.singleValueContainer()
                let dateString = try container.decode(String.self)
                let f1 = ISO8601DateFormatter()
                f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let d1 = f1.date(from: dateString) { return d1 }
                let f2 = ISO8601DateFormatter()
                f2.formatOptions = [.withInternetDateTime]
                if let d2 = f2.date(from: dateString) { return d2 }
                throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected ISO8601 date (with or without fractional seconds)"))
            }
            return decoder
        }

        // First check if conversation exists
        let me = session.user.id.uuidString
        let twoParticipantArray = "{\"\(me)\",\"\(otherUserID)\"}"
        let encodedTwoParticipantArray = twoParticipantArray.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? twoParticipantArray
        let checkUrl = URL(string: "\(supabaseUrl)/rest/v1/conversations?participant_ids=cs.\(encodedTwoParticipantArray)")!
        print("[SupabaseService] createOrGetConversation check URL=\(checkUrl.absoluteString)")

        func makeCheckRequest() -> URLRequest {
            var req = URLRequest(url: checkUrl)
            if let accessToken = AuthService.shared.session?.accessToken {
                req.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            } else {
                req.addValue("Bearer \(self.supabaseKey)", forHTTPHeaderField: "Authorization")
            }
            req.addValue(self.supabaseKey, forHTTPHeaderField: "apikey")
            return req
        }

        let (checkData, _) = try await URLSession.shared.data(for: makeCheckRequest())
        if let json = String(data: checkData, encoding: .utf8) {
            print("[SupabaseService] createOrGetConversation check response=\(json)")
        }

        let existingConversations = try makeConversationDecoder().decode([Conversation].self, from: checkData)
        if let existing = existingConversations.first {
            return existing
        }

        // Create new conversation (request server to return the created row)
        let createUrl = URL(string: "\(supabaseUrl)/rest/v1/conversations?select=*")!
        print("[SupabaseService] createOrGetConversation create URL=\(createUrl.absoluteString)")
        var createRequest = URLRequest(url: createUrl)
        createRequest.httpMethod = "POST"
        createRequest.addValue("application/json", forHTTPHeaderField: "Content-Type")
        createRequest.addValue("return=representation", forHTTPHeaderField: "Prefer")
        if let accessToken = AuthService.shared.session?.accessToken {
            createRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        } else {
            createRequest.addValue("Bearer \(self.supabaseKey)", forHTTPHeaderField: "Authorization")
        }
        createRequest.addValue(self.supabaseKey, forHTTPHeaderField: "apikey")

        let now = ISO8601DateFormatter().string(from: Date())
        let body: [String: Any] = [
            "participant_ids": [session.user.id.uuidString, otherUserID],
            "updated_at": now,
            "created_at": now
        ]
        createRequest.httpBody = try? JSONSerialization.data(withJSONObject: body)
        if let bodyString = String(data: createRequest.httpBody ?? Data(), encoding: .utf8) {
            print("[SupabaseService] createOrGetConversation create body=\(bodyString)")
        }

        let (createData, createResponse) = try await URLSession.shared.data(for: createRequest)
        if let http = createResponse as? HTTPURLResponse {
            print("[SupabaseService] createOrGetConversation create status=\(http.statusCode) length=\(createData.count)")
        }

        // If server returned the row JSON, decode it
        if !createData.isEmpty {
            if let json = String(data: createData, encoding: .utf8) {
                print("[SupabaseService] createOrGetConversation create response=\(json)")
            }
            // PostgREST returns an array for insert+return=representation
            let list = try makeConversationDecoder().decode([Conversation].self, from: createData)
            guard let convo = list.first else {
                throw NSError(domain: "SupabaseService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Create returned empty result"])
            }
            return convo
        }

        // Fallback: empty body (201 No Content) - re-query using the same check URL
        print("[SupabaseService] createOrGetConversation empty body; falling back to check fetch")
        let (fallbackData, _) = try await URLSession.shared.data(for: makeCheckRequest())
        if let json = String(data: fallbackData, encoding: .utf8) {
            print("[SupabaseService] createOrGetConversation fallback check response=\(json)")
        }
        let fallbackList = try makeConversationDecoder().decode([Conversation].self, from: fallbackData)
        guard let convo = fallbackList.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Conversation not found after insert"])
        }
        return convo
    }

    // MARK: - Direct Messages (Async helpers)

    // Wrapper to encode arbitrary JSON values when using PostgREST insert
    private struct EncodableValue: Encodable {
        let value: Any
        init(_ value: Any) { self.value = value }
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            if let v = value as? Encodable {
                if let v = v as? String { try container.encode(v) }
                else if let v = v as? Int { try container.encode(v) }
                else if let v = v as? Double { try container.encode(v) }
                else if let v = v as? Bool { try container.encode(v) }
                else if let v = v as? [Encodable] {
                    // Fallback encode array via JSONSerialization
                    let data = try JSONSerialization.data(withJSONObject: v.map { $0 }, options: [])
                    let text = String(data: data, encoding: .utf8)
                    try container.encode(text)
                } else {
                    let data = try JSONEncoder().encode(MessagingAnyEncodable(value))
                    let text = String(data: data, encoding: .utf8)
                    try container.encode(text)
                }
            } else {
                let data = try JSONSerialization.data(withJSONObject: value, options: [])
                let text = String(data: data, encoding: .utf8)
                try container.encode(text)
            }
        }
    }

    private struct MessagingAnyEncodable: Encodable {
        private let _encode: (Encoder) throws -> Void
        init(_ encodable: Any) {
            if let enc = encodable as? Encodable {
                _encode = { try enc.encode(to: $0) }
            } else {
                _encode = { encoder in
                    var container = encoder.singleValueContainer()
                    try container.encodeNil()
                }
            }
        }
        func encode(to encoder: Encoder) throws { try _encode(encoder) }
    }

    /// Send a direct message (async) using the current authenticated user as sender
    func sendDirectMessageAsync(conversationId: String, content: String, messageType: String? = nil, attachment: MessageAttachment? = nil) async throws -> DirectMessage {
        // Content filter
        let filter = ContentFilterService.shared.filterContent(content)
        guard filter.isAppropriate else {
            throw NSError(domain: "SupabaseService", code: 400, userInfo: [NSLocalizedDescriptionKey: filter.errorMessage ?? "Inappropriate content"])
        }
        guard let userId = authService.session?.user.id.uuidString else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        struct Insert: Encodable {
            let id: String
            let conversation_id: String
            let sender_id: String
            let content: String
            let timestamp: String
            let is_read: Bool
            let message_type: String?
            let attachment: EncodableValue?
        }

        let newId = UUID().uuidString
        let attachmentValue: EncodableValue? = attachment.map { EncodableValue($0) }

        let insert = Insert(
            id: newId,
            conversation_id: conversationId,
            sender_id: userId,
            content: content,
            timestamp: Date().iso8601,
            is_read: false,
            message_type: messageType,
            attachment: attachmentValue
        )

        // Insert message
        try await client.database
            .from("direct_messages")
            .insert(insert)
            .execute()

        // After insert, notify other participants
        do {
            // Fetch sender profile for display name
            let senderProfiles: [Profile] = try await client.database
                .from("profiles")
                .select()
                .eq("id", value: userId)
                .limit(1)
                .execute()
                .value
            let senderName = senderProfiles.first?.displayName ?? senderProfiles.first?.username ?? "Someone"

            // Fetch conversation participants
            let conversations: [Conversation] = try await client.database
                .from("conversations")
                .select("id, participantIds:participant_ids, updatedAt:updated_at")
                .eq("id", value: conversationId)
                .limit(1)
                .execute()
                .value
            if let convo = conversations.first {
                let recipients = convo.participantIds.filter { $0.lowercased() != userId.lowercased() }
                for recipientId in recipients {
                    await SocialNotificationService.shared.sendMessageNotification(
                        to: recipientId,
                        from: senderName,
                        messageContent: content,
                        conversationId: conversationId
                    )
                }
            }
        } catch {
            // Best-effort notification; ignore failures
        }

        // Return minimal local model (optimistic)
        let decoder = ISO8601DateFormatter()
        let ts = decoder.date(from: insert.timestamp) ?? Date()
        let attachmentObj: MessageAttachment? = attachment
        return DirectMessage(id: newId, conversationId: conversationId, senderId: userId, content: content, timestamp: ts, isRead: false, messageType: messageType, attachment: attachmentObj)
    }

    /// Mark all messages in a conversation as read for the current user
    func markMessagesRead(conversationId: String) async throws {
        guard let userId = authService.session?.user.id.uuidString else { throw DataExportError.notAuthenticated }
        _ = try await client.database
            .from("direct_messages")
            .update(["is_read": true])
            .eq("conversation_id", value: conversationId)
            .neq("sender_id", value: userId)
            .eq("is_read", value: false)
            .execute()
    }

    /// Count unread messages across all conversations for the current user
    func fetchTotalUnreadMessages() async throws -> Int {
        guard let userId = authService.session?.user.id.uuidString else { return 0 }
        print("[DM][Unread] fetchTotalUnreadMessages for user=\(userId.prefix(8))")

        // Get my conversations first
        let convos: [Conversation] = try await client.database
            .from("conversations")
            .select("id, participantIds:participant_ids, updatedAt:updated_at")
            .contains("participant_ids", value: [userId])
            .execute()
            .value
        print("[DM][Unread] conversations count=\(convos.count)")

        guard !convos.isEmpty else { return 0 }
        let convoIds = Set(convos.map { $0.id })

        // Fetch unread messages and count client-side to avoid complex server filters
        let unread: [DirectMessage] = try await client.database
            .from("direct_messages")
            .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
            .in("conversation_id", values: Array(convoIds))
            .eq("is_read", value: false)
            .execute()
            .value
        print("[DM][Unread] unread fetched (all senders) count=\(unread.count)")

        let otherSenderUnread = unread.filter { $0.senderId.lowercased() != userId.lowercased() }
        let total = otherSenderUnread.count
        print("[DM][Unread] unread from others count=\(total)")

        // Optional: per-conversation sample breakdown (top 5)
        var perConvo: [String: Int] = [:]
        for msg in otherSenderUnread { perConvo[msg.conversationId, default: 0] += 1 }
        let top5 = perConvo.sorted { $0.value > $1.value }.prefix(5)
        if !top5.isEmpty {
            let preview = top5.map { "\($0.key.prefix(6)):\($0.value)" }.joined(separator: ", ")
            print("[DM][Unread] top convos: \(preview)")
        }
        return total
    }

    /// Fetch recently messaged people for share sheet
    func fetchRecentlyMessaged(limit: Int = 8) async throws -> [Profile] {
        guard let userId = authService.session?.user.id.uuidString else {
            print("[SupabaseService] fetchRecentlyMessaged: Not authenticated")
            return []
        }

        print("[SupabaseService] fetchRecentlyMessaged for user \(userId.prefix(8))")

        // Try conversations approach first
        do {
            let profiles = try await fetchRecentlyMessagedFromConversations(userId: userId, limit: limit)
            if !profiles.isEmpty {
                print("[SupabaseService] fetchRecentlyMessaged returning \(profiles.count) profiles from conversations")
                return profiles
            }
        } catch {
            print("[SupabaseService] Conversations approach failed: \(error), trying direct messages approach")
        }

        // Fallback to direct messages approach
        return try await fetchRecentlyMessagedFromDirectMessages(userId: userId, limit: limit)
    }

    private func fetchRecentlyMessagedFromConversations(userId: String, limit: Int) async throws -> [Profile] {
        // Get conversations ordered by most recent activity
        let conversations: [Conversation] = try await client.database
            .from("conversations")
            .select("id, participantIds:participant_ids, updatedAt:updated_at")
            .contains("participant_ids", value: [userId])
            .order("updated_at", ascending: false)
            .limit(limit * 2) // Get more than needed in case some fail to resolve
            .execute()
            .value

        print("[SupabaseService] Found \(conversations.count) recent conversations")

        var recentProfiles: [Profile] = []

        for conversation in conversations {
            print("[SupabaseService] Processing conversation \(conversation.id) with participants: \(conversation.participantIds)")

            // Find the other participant (not the current user) - use case-insensitive comparison
            let userIdLower = userId.lowercased()
            let otherParticipantIds = conversation.participantIds.filter { $0.lowercased() != userIdLower }

            print("[SupabaseService] Other participants after filtering: \(otherParticipantIds)")

            guard let otherParticipantId = otherParticipantIds.first else {
                print("[SupabaseService] No other participant found in conversation \(conversation.id) - this might be a solo conversation")
                continue
            }

            do {
                print("[SupabaseService] Fetching profile for user \(otherParticipantId.prefix(8))")
                let profile = try await fetchUserProfileAsync(userId: otherParticipantId)
                recentProfiles.append(profile)
                print("[SupabaseService] Added recent contact: \(profile.displayName ?? profile.username ?? "Unknown") (id: \(profile.id.prefix(8)))")

                // Stop when we have enough
                if recentProfiles.count >= limit {
                    break
                }
            } catch {
                print("[SupabaseService] Failed to fetch profile for \(otherParticipantId): \(error)")
                continue
            }
        }

        return recentProfiles
    }

    private func fetchRecentlyMessagedFromDirectMessages(userId: String, limit: Int) async throws -> [Profile] {
        print("[SupabaseService] Using direct messages approach to find recent contacts")

        // Get unique sender IDs from direct messages I've received, ordered by most recent
        let incomingMessages: [DirectMessage] = try await client.database
            .from("direct_messages")
            .select("senderId:sender_id, timestamp")
            .neq("sender_id", value: userId) // Messages from others
            .order("timestamp", ascending: false)
            .limit(limit * 10) // Get more to find unique senders
            .execute()
            .value

        // Get unique sender IDs from direct messages I've sent, ordered by most recent
        let outgoingMessages: [DirectMessage] = try await client.database
            .from("direct_messages")
            .select("conversationId:conversation_id, timestamp")
            .eq("sender_id", value: userId) // Messages I sent
            .order("timestamp", ascending: false)
            .limit(limit * 10) // Get more to analyze conversations
            .execute()
            .value

        // Get conversation details for my outgoing messages to find recipients
        var recipientIds: Set<String> = []
        for message in outgoingMessages {
            do {
                let conversations: [Conversation] = try await client.database
                    .from("conversations")
                    .select("participantIds:participant_ids")
                    .eq("id", value: message.conversationId)
                    .execute()
                    .value

                if let conversation = conversations.first {
                    let userIdLower = userId.lowercased()
                    let otherParticipants = conversation.participantIds.filter { $0.lowercased() != userIdLower }
                    recipientIds.formUnion(otherParticipants)
                }
            } catch {
                print("[SupabaseService] Failed to get conversation for message: \(error)")
            }
        }

        // Combine senders from incoming messages with recipients from outgoing messages
        let senderIds = Set(incomingMessages.map { $0.senderId })
        let allContactIds = Array(senderIds.union(recipientIds))

        print("[SupabaseService] Found \(allContactIds.count) unique contacts from direct messages")

        var recentProfiles: [Profile] = []
        for contactId in allContactIds.prefix(limit) {
            do {
                let profile = try await fetchUserProfileAsync(userId: contactId)
                recentProfiles.append(profile)
                print("[SupabaseService] Added recent contact: \(profile.displayName ?? profile.username ?? "Unknown") (id: \(profile.id.prefix(8)))")
            } catch {
                print("[SupabaseService] Failed to fetch profile for \(contactId): \(error)")
            }
        }

        return recentProfiles
    }

    // MARK: - Realtime Messaging

    func subscribeToMessages(conversationId: String, onInsert: @escaping (DirectMessage) -> Void) async {
        if messageChannels[conversationId] != nil { return }
        guard let token = authService.session?.accessToken else {
            print("[SupabaseService][Realtime][DM] No session; skipping subscribe for convo=\(conversationId)")
            return
        }

        print("[SupabaseService][Realtime][DM] Connecting, token prefix=\(token.prefix(8))")
        client.realtime.setAuth(token)
        client.realtime.connect()
        let channel = client.realtime.channel("realtime:public:direct_messages")

        channel.on(
            "postgres_changes",
            filter: ChannelFilter(
                event: "INSERT",
                schema: "public",
                table: "direct_messages",
                filter: "conversation_id=eq.\(conversationId)"
            )
        ) { message in
            if let record = message.payload["record"] as? [String: Any],
               let msg = Self.decodeDirectMessage(from: record) {
                Task { @MainActor in onInsert(msg) }
            }
        }

        await channel.subscribe()
        messageChannels[conversationId] = channel
    }

    func unsubscribeFromMessages(conversationId: String) {
        if let channel = messageChannels[conversationId] {
            channel.unsubscribe()
            messageChannels.removeValue(forKey: conversationId)
        }
    }

    private static func decodeDirectMessage(from dict: [String: Any]) -> DirectMessage? {
        guard let id = dict["id"] as? String,
              let conversationId = dict["conversation_id"] as? String,
              let senderId = dict["sender_id"] as? String,
              let content = dict["content"] as? String,
              let timestampString = dict["timestamp"] as? String,
              let isRead = dict["is_read"] as? Bool else { return nil }
        let formatter = ISO8601DateFormatter()
        let ts = formatter.date(from: timestampString) ?? Date()
        var attachmentObj: MessageAttachment? = nil
        if let attachmentAny = dict["attachment"] {
            if let jsonString = attachmentAny as? String, let data = jsonString.data(using: .utf8) {
                attachmentObj = try? JSONDecoder().decode(MessageAttachment.self, from: data)
            } else if JSONSerialization.isValidJSONObject(attachmentAny),
                      let data = try? JSONSerialization.data(withJSONObject: attachmentAny) {
                attachmentObj = try? JSONDecoder().decode(MessageAttachment.self, from: data)
            }
        }
        let messageType = dict["message_type"] as? String
        return DirectMessage(id: id, conversationId: conversationId, senderId: senderId, content: content, timestamp: ts, isRead: isRead, messageType: messageType, attachment: attachmentObj)
    }

    // Subscribe to all message inserts (used for conversation list refresh)
    func subscribeToAllMessages(onInsert: @escaping (DirectMessage) -> Void) async {
        if allMessagesChannel != nil { return }
        client.realtime.connect()
        let channel = client.realtime.channel("realtime:public:direct_messages")
        channel.on(
            "postgres_changes",
            filter: ChannelFilter(
                event: "INSERT",
                schema: "public",
                table: "direct_messages"
            )
        ) { message in
            if let record = message.payload["record"] as? [String: Any],
               let msg = Self.decodeDirectMessage(from: record) {
                Task { @MainActor in onInsert(msg) }
            }
        }
        await channel.subscribe()
        allMessagesChannel = channel
    }

    func unsubscribeFromAllMessages() {
        allMessagesChannel?.unsubscribe()
        allMessagesChannel = nil
    }
}
