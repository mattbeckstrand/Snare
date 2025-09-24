import Foundation
import Supabase
import Realtime

@MainActor
extension SupabaseService {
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


