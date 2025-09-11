import SwiftUI
import Combine

struct MessagesView: View {
    @StateObject private var viewModel = ConversationListViewModel()
    @State private var showingSearch = false
    @State private var cancellables: Set<AnyCancellable> = []
    
    var body: some View {
        NavigationView {
            Group {
                if viewModel.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.items.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(viewModel.items) { item in
                                NavigationLink(destination: ConversationThreadView(viewModel: ConversationThreadViewModel(conversationId: item.conversation.id))) {
                                    ConversationRowView(
                                        title: item.otherParticipant?.displayName ?? item.otherParticipant?.username ?? "Conversation",
                                        subtitle: {
                                            if let last = item.lastMessage {
                                                let myId = AuthService.shared.session?.user.id.uuidString ?? ""
                                                let mine = myId.lowercased() == last.senderId.lowercased()
                                                return mine ? "You: \(last.content)" : last.content
                                            } else {
                                                return ""
                                            }
                                        }(),
                                        avatarURL: item.otherParticipant?.avatar_url,
                                        timestamp: item.lastMessage?.timestamp,
                                        isUnread: item.unreadFromOtherCount > 0
                                    )
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 4)
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .navigationTitle("Messages")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingSearch = true }) {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New Message")
                }
            }
            .background(
                LinearGradient(
                    colors: [
                        Color(UIColor.systemBackground),
                        Color(UIColor.secondarySystemBackground)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
        }
        .onAppear { viewModel.load(); viewModel.startRealtime() }
        .onDisappear { viewModel.stopRealtime() }
        .sheet(isPresented: $showingSearch) {
            UserSearchView { profile in
                // Create or get conversation and navigate by reloading list
                print("[MessagesView] onSelect called for user id=\(profile.id)")
                SupabaseService.shared.createOrGetConversation(withUserID: profile.id)
                    .sink(receiveCompletion: { completion in
                        switch completion {
                        case .finished:
                            print("[MessagesView] createOrGetConversation finished")
                        case .failure(let error):
                            print("[MessagesView][Error] createOrGetConversation failed: \(error)")
                        }
                    }, receiveValue: { conversation in
                        print("[MessagesView] createOrGetConversation success id=\(conversation.id)")
                        DispatchQueue.main.async {
                            viewModel.load()
                        }
                    })
                    .store(in: &cancellables)
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            Text("Messages")
                .font(.title2)
                .fontWeight(.semibold)
            Text("Start a conversation from a user's profile or search.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // onNewMessageTapped replaced by sheet presentation
}

#Preview {
    MessagesView()
}

