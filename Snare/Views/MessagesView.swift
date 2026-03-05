import SwiftUI
import Combine

struct MessagesView: View {
    @StateObject private var viewModel = ConversationListViewModel()
    @State private var showingSearch = false
    @State private var cancellables: Set<AnyCancellable> = []
    @State private var activeConversationId: String? = nil
    @State private var pendingConversationId: String? = nil
    @State private var selectedUserIdForNewChat: String? = nil
    
    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(UIColor.systemBackground),
                        Color(UIColor.secondarySystemBackground)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                Group {
                    if viewModel.isLoading {
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(0..<6, id: \.self) { _ in
                                    ConversationRowSkeleton()
                                        .padding(.horizontal, 16)
                                        .overlay(Divider().padding(.leading, 72), alignment: .bottom)
                                }
                            }
                            .padding(.top, 8)
                        }
                        .scrollIndicators(.hidden)
                    } else if viewModel.items.isEmpty {
                        emptyState
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(viewModel.items) { item in
                                    Button(action: { activeConversationId = item.conversation.id }) {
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
                                    .buttonStyle(.plain)
                                    .padding(.horizontal, 16)
                                    .overlay(Divider().padding(.leading, 72), alignment: .bottom)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                }
            }
            // Hidden programmatic navigation to a conversation thread
            .background(
                NavigationLink(
                    destination: Group {
                        if let id = activeConversationId {
                            ConversationThreadView(viewModel: ConversationThreadViewModel(conversationId: id))
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { activeConversationId != nil },
                        set: { if !$0 { activeConversationId = nil } }
                    )
                ) { EmptyView() }
                .hidden()
            )
            // Hidden navigation to launch a new chat after search dismisses
            .background(
                NavigationLink(
                    destination: Group {
                        if let userId = selectedUserIdForNewChat {
                            ConversationThreadLauncherView(userId: userId)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedUserIdForNewChat != nil },
                        set: { if !$0 { selectedUserIdForNewChat = nil } }
                    )
                ) { EmptyView() }
                .hidden()
            )
            .navigationBarTitleDisplayMode(.large)
            .navigationTitle("Messages")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismissSelf() }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingSearch = true }) {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New Message")
                }
            }
        }
        .onAppear { viewModel.load(); viewModel.startRealtime() }
        .onDisappear { viewModel.stopRealtime() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20, coordinateSpace: .local)
                .onEnded { value in
                    let isFromLeftEdge = value.startLocation.x < 24
                    let isHorizontalSwipe = value.translation.width > 80 && abs(value.translation.height) < 100
                    if isFromLeftEdge && isHorizontalSwipe {
                        dismissSelf()
                    }
                }
        )
        .fullScreenCover(isPresented: $showingSearch, onDismiss: {
            // When the search closes, if a user was chosen, the hidden link will push the launcher
        }) {
            UserSearchView { profile in
                // Capture selection and dismiss; push will occur via hidden link
                DispatchQueue.main.async {
                    self.selectedUserIdForNewChat = profile.id
                    self.showingSearch = false
                }
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.blue.opacity(0.08))
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.blue)
            }
            .frame(width: 88, height: 88)

            Text("No Messages Yet")
                .font(.title2).fontWeight(.semibold)
            Text("Start a conversation from a user's profile or search.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button(action: { showingSearch = true }) {
                HStack {
                    Image(systemName: "magnifyingglass")
                    Text("Find someone to message")
                        .fontWeight(.semibold)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.blue.opacity(0.12))
                )
            }
            .buttonStyle(.plain)
            .foregroundColor(.blue)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func dismissSelf() {
        #if canImport(UIKit)
        UIApplication.shared.windows.first { $0.isKeyWindow }?.rootViewController?.dismiss(animated: true)
        #endif
    }
    
    private func navigateToNewChat(withUserId userId: String) {
        // Navigate via a temporary route that will resolve/create the conversation and show the thread
        // We accomplish this by pushing a launcher view in the same NavigationStack using a presentation helper
        // Strategy: use the existing hidden NavigationLink by first creating a conversation id indirectly.
        // Instead of juggling the hidden link, present a lightweight hosting controller push.
        #if canImport(UIKit)
        if let root = UIApplication.shared.windows.first { $0.isKeyWindow }?.rootViewController {
            let launcher = UIHostingController(rootView: ConversationThreadLauncherView(userId: userId))
            launcher.modalPresentationStyle = .fullScreen
            if let nav = root.presentedViewController as? UINavigationController {
                nav.pushViewController(launcher, animated: true)
            } else if let nav = root as? UINavigationController {
                nav.pushViewController(launcher, animated: true)
            } else {
                root.present(launcher, animated: true)
            }
        }
        #endif
    }
    
    // onNewMessageTapped replaced by sheet presentation
}

#Preview {
    MessagesView()
}

