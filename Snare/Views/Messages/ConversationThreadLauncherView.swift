import SwiftUI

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
                    Text("Starting chat...")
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
        Task {
            do {
                let conversation = try await SupabaseService.shared.createOrGetConversation(withUserID: userId)
                await MainActor.run {
                    self.isLoading = false
                    self.conversationId = conversation.id
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
}

#Preview {
    ConversationThreadLauncherView(userId: "demo-user")
}


