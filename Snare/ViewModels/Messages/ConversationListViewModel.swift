import Foundation
import Combine
import Supabase

@MainActor
final class ConversationListViewModel: ObservableObject {
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var items: [ConversationListItem] = []

    struct ConversationListItem: Identifiable {
        let id: String
        let conversation: Conversation
        var otherParticipant: Profile?
        var lastMessage: DirectMessage?
        var unreadFromOtherCount: Int = 0
    }

    private let supabase = SupabaseService.shared
    private var cancellables: Set<AnyCancellable> = []
    private var isSubscribed = false

    func load() {
        isLoading = true
        errorMessage = nil
        print("[ConversationListVM] load() start")

        supabase
            .fetchConversations()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                guard let self = self else { return }
                switch completion {
                case .failure:
                    self.isLoading = false
                    self.errorMessage = "Failed to load conversations."
                    print("[ConversationListVM][Error] fetchConversations failed")
                case .finished:
                    break
                }
            } receiveValue: { [weak self] conversations in
                guard let self = self else { return }
                print("[ConversationListVM] fetchConversations success count=\(conversations.count)")
                Task { await self.buildItems(from: conversations) }
            }
            .store(in: &cancellables)
    }

    func startRealtime() {
        // Intentionally no-op: global realtime disabled; thread-only realtime in ConversationThreadView
    }

    func stopRealtime() { }

    private func buildItems(from conversations: [Conversation]) async {
        var builtItems: [ConversationListItem] = conversations.map { convo in
            ConversationListItem(id: convo.id, conversation: convo, otherParticipant: nil, lastMessage: nil, unreadFromOtherCount: 0)
        }

        // Pre-compute unread counts across all conversations (one query)
        var unreadCountByConversation: [String: Int] = [:]
        if let myUserId = AuthService.shared.session?.user.id.uuidString, !builtItems.isEmpty {
            let conversationIds = builtItems.map { $0.conversation.id }
            do {
                let unreadMessages: [DirectMessage] = try await supabase.client.database
                    .from("direct_messages")
                    .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
                    .in("conversation_id", values: conversationIds)
                    .eq("is_read", value: false)
                    .execute()
                    .value
                let myLower = myUserId.lowercased()
                for msg in unreadMessages where msg.senderId.lowercased() != myLower {
                    unreadCountByConversation[msg.conversationId, default: 0] += 1
                }
            } catch {
                // Silent fail for unread aggregation
            }
        }

        for index in builtItems.indices {
            let convo = builtItems[index].conversation

            // Resolve other participant profile
            if let otherId = otherParticipantId(for: convo) {
                do {
                    let profile = try await supabase.fetchUserProfileAsync(userId: otherId)
                    builtItems[index].otherParticipant = profile
                } catch {
                    // Silent fail for profile fetch
                }
            }

            // Fetch last message (fast single-row query)
            do {
                let messages: [DirectMessage] = try await supabase.client.database
                    .from("direct_messages")
                    .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
                    .eq("conversation_id", value: convo.id)
                    .order("timestamp", ascending: false)
                    .limit(1)
                    .execute()
                    .value
                builtItems[index].lastMessage = messages.first
                if let preview = messages.first?.content { print("[ConversationListVM] lastMessage preview=\(preview.prefix(50))") }
            } catch {
                // Silent fail for last message
            }

            // Attach unread count
            builtItems[index].unreadFromOtherCount = unreadCountByConversation[convo.id] ?? 0
        }

        self.items = builtItems
        self.isLoading = false
        print("[ConversationListVM] buildItems finished count=\(builtItems.count)")
    }

    private func otherParticipantId(for conversation: Conversation) -> String? {
        guard let me = AuthService.shared.session?.user.id.uuidString else { return nil }
        let myLower = me.lowercased()
        return conversation.participantIds.first { $0.lowercased() != myLower }
    }
}


