import SwiftUI
import Combine

struct ConversationThreadLauncherView: View {
    let userId: String
    @State private var conversationId: String? = nil
    @State private var errorMessage: String? = nil
    @State private var isLoading: Bool = true

    var body: some View {
        Group {
            if let id = conversationId {
                ConversationThreadView(viewModel: ConversationThreadViewModel(conversationId: id))
            } else if let message = errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                    Text("Couldn't start the conversation")
                        .font(.headline)
                    Text(message)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button(action: { resolveOrCreateConversation() }) {
                        Text("Try again").fontWeight(.semibold)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isLoading {
                VStack(spacing: 12) {
                    Circle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 64, height: 64)
                        .overlay(
                            ProgressView().progressViewStyle(CircularProgressViewStyle())
                        )
                    Text("Starting chat…")
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text("Creating a secure thread")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { resolveOrCreateConversation() }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("Chat")
    }

    private func resolveOrCreateConversation() {
        isLoading = true
        errorMessage = nil
        SupabaseService.shared.createOrGetConversation(withUserID: userId)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completion in
                switch completion {
                case .finished:
                    break
                case .failure(let error):
                    self.isLoading = false
                    self.errorMessage = error.localizedDescription
                }
            }, receiveValue: { conversation in
                self.isLoading = false
                self.conversationId = conversation.id
            })
            .store(in: &ConversationThreadLauncherViewCancellables.shared.set)
    }
}

private final class ConversationThreadLauncherViewCancellables {
    static let shared = ConversationThreadLauncherViewCancellables()
    var set: Set<AnyCancellable> = []
    private init() {}
}

#Preview {
    ConversationThreadLauncherView(userId: "demo-user")
}


