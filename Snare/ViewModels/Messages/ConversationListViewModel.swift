import Foundation
import Combine
import Supabase

@MainActor
final class ConversationListViewModel: ObservableObject {
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var items: [ConversationListItem] = []

    struct ConversationListItem: Identifiable, Codable {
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
        errorMessage = nil
        print("[ConversationListVM] load() start")

        // Show cached items immediately if available (improves perceived performance)
        if let cached = loadCachedItems(), !cached.isEmpty {
            self.items = cached
            self.isLoading = false
        } else {
            self.isLoading = true
        }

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
        // Capture dependencies and user id eagerly
        let service = supabase
        let myUserId = AuthService.shared.session?.user.id.uuidString

        // Perform heavy work off the main actor
        let finalItems: [ConversationListItem] = await Task.detached(priority: .userInitiated) {
            // Prepare base items
            var initialItems: [ConversationListViewModel.ConversationListItem] = conversations.map { convo in
                ConversationListViewModel.ConversationListItem(id: convo.id, conversation: convo, otherParticipant: nil, lastMessage: nil, unreadFromOtherCount: 0)
            }

            // Pre-compute unread counts across all conversations (one query)
            var unreadCountByConversation: [String: Int] = [:]
            if let myUserId, !initialItems.isEmpty {
                let conversationIds = initialItems.map { $0.conversation.id }
                if let unreadMessages: [DirectMessage] = try? await service.client.database
                    .from("direct_messages")
                    .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
                    .in("conversation_id", values: conversationIds)
                    .eq("is_read", value: false)
                    .execute()
                    .value {
                    let myLower = myUserId.lowercased()
                    for msg in unreadMessages where msg.senderId.lowercased() != myLower {
                        unreadCountByConversation[msg.conversationId, default: 0] += 1
                    }
                }
            }

            // Helper to find other participant id without accessing MainActor
            let myLower = myUserId?.lowercased()

            // Build per-conversation details concurrently
            var finalItems = initialItems
            await withTaskGroup(of: (Int, ConversationListViewModel.ConversationListItem).self) { group in
                for (index, baseItem) in initialItems.enumerated() {
                    group.addTask {
                        var item = baseItem
                        let convo = baseItem.conversation

                        // Resolve other participant id
                        let otherId: String? = {
                            guard let myLower else { return nil }
                            return convo.participantIds.first { $0.lowercased() != myLower }
                        }()

                        // Resolve other participant profile
                        if let otherId,
                           let profile = try? await service.fetchUserProfileAsync(userId: otherId) {
                            item.otherParticipant = profile
                        }

                        // Fetch last message (fast single-row query)
                        if let messages: [DirectMessage] = try? await service.client.database
                            .from("direct_messages")
                            .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
                            .eq("conversation_id", value: convo.id)
                            .order("timestamp", ascending: false)
                            .limit(1)
                            .execute()
                            .value {
                            item.lastMessage = messages.first
                        }

                        // Attach unread count
                        item.unreadFromOtherCount = unreadCountByConversation[convo.id] ?? 0

                        return (index, item)
                    }
                }

                for await (index, item) in group {
                    finalItems[index] = item
                }
            }

            return finalItems
        }.value

        self.items = finalItems
        self.isLoading = false
        saveCachedItems(finalItems)
        print("[ConversationListVM] buildItems finished count=\(finalItems.count)")
    }

    private func otherParticipantId(for conversation: Conversation) -> String? {
        guard let me = AuthService.shared.session?.user.id.uuidString else { return nil }
        let myLower = me.lowercased()
        return conversation.participantIds.first { $0.lowercased() != myLower }
    }

    // MARK: - Lightweight Disk Cache
    private var cacheFileURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("conversation_list_cache.json")
    }

    private func loadCachedItems() -> [ConversationListItem]? {
        let url = cacheFileURL
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            let items = try JSONDecoder().decode([ConversationListItem].self, from: data)
            return items
        } catch {
            return nil
        }
    }

    private func saveCachedItems(_ items: [ConversationListItem]) {
        let url = cacheFileURL
        do {
            let data = try JSONEncoder().encode(items)
            try data.write(to: url, options: [.atomic])
        } catch {
            // Best-effort cache
        }
    }
}


