import Foundation
import Combine

@MainActor
final class ConversationThreadViewModel: ObservableObject {
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var messages: [DirectMessage] = []
    @Published var draft: String = ""

    let conversationId: String
    private let supabase = SupabaseService.shared
    private var cancellables: Set<AnyCancellable> = []

    init(conversationId: String) {
        self.conversationId = conversationId
    }

    func load() {
        isLoading = true
        errorMessage = nil
        supabase.fetchDirectMessages(conversationID: conversationId)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                guard let self = self else { return }
                self.isLoading = false
                if case .failure = completion { self.errorMessage = "Failed to load messages." }
            } receiveValue: { [weak self] msgs in
                self?.messages = msgs
                Task { try? await self?.markRead() }
            }
            .store(in: &cancellables)
    }

    func startRealtime() {
        Task { [conversationId] in
            await supabase.subscribeToMessages(conversationId: conversationId) { [weak self] newMessage in
                guard let self = self else { return }
                self.messages.append(newMessage)
            }
        }
    }

    func stopRealtime() {
        supabase.unsubscribeFromMessages(conversationId: conversationId)
    }

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let pending = text
        draft = ""
        Task {
            do {
                let sent = try await supabase.sendDirectMessageAsync(conversationId: conversationId, content: pending)
                messages.append(sent)
            } catch {
                errorMessage = "Failed to send message."
            }
        }
    }

    func markRead() async throws {
        try await supabase.markMessagesRead(conversationId: conversationId)
    }
}


