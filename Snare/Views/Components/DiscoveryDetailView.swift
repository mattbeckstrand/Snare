import SwiftUI

/// Detailed view for a Discovery share, mirroring ReviewDetailView styling (likes, comments, share).
struct DiscoveryDetailView: View {
    let discovery: Discovery
    let profile: Profile?
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // Social state (placeholder, backend integration TBD)
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var showComments = false
    @State private var showShareSheet = false
    @State private var showOptionsSheet = false
    
    // Comments
    @State private var comments: [DiscoveryComment] = []
    @State private var newComment: String = ""
    @State private var replyTarget: DiscoveryComment? = nil
    @FocusState private var isInputFocused: Bool

    @StateObject private var reviewCommentService = ReviewCommentService.shared // unchanged for likes placeholder
    
    private var song: Song? { discovery.toSong() }
    
    // Check if current user is the creator
    private var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { 
            print("🐛 [DiscoveryDetailView] No current user ID found")
            return false 
        }
        let discoveryUserIdLower = discovery.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        let altCurrentIdLower = String(describing: currentUserId).lowercased()
        let isCreator = discoveryUserIdLower == currentIdLower || discoveryUserIdLower == altCurrentIdLower
        
        print("🐛 [DiscoveryDetailView] Ownership check:")
        print("🐛   Discovery user ID: \(discovery.userId)")
        print("🐛   Current user ID: \(currentUserId.uuidString)")
        print("🐛   Is creator: \(isCreator)")
        
        return isCreator
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                headerRow
                // Discovery pill (matches feed style)
                discoveryPill
                    .padding(.vertical, 2)
                
                // Artwork
                if let song = song {
                    MusicArtworkView(song: song)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .clipped()
                        .cornerRadius(12)
                }
                
                // Album title and artist (clearly distinguished from comments)
                VStack(alignment: .leading, spacing: 4) {
                    Text(discovery.title ?? "Unknown")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.primary)
                    
                    if let artist = discovery.artist, !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
                
                // User's message/comment (if any)
                if let message = discovery.message, !message.isEmpty {
                    Text(message)
                        .font(.body)
                        .foregroundColor(.primary)
                        .padding(.vertical, 4)
                }
                
                // Timestamp
                Text(discovery.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.footnote)
                    .foregroundColor(.secondary)
                
                // Social bar
                HStack(spacing: 24) {
                    likeButton
                    commentButton
                    shareButton
                }
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.primary)
                
                Divider().padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(comments) { comment in
                        IGDiscoveryCommentRowView(comment: comment, onReply: {
                            replyTarget = comment
                        }, onDelete: {
                            Task { await loadComments() }
                        })
                    }
                }
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            replyComposerView
        }
        .navigationTitle("Post")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left")
                        .appTextStyle(.body)
                }
            }
        }
        .sheet(isPresented: $showOptionsSheet) {
            DiscoveryOptionsSheet(
                isCurrentUserCreator: isCurrentUserCreator,
                onDelete: { deleteDiscovery() },
                onReport: { /* TODO report */ }
            )
        }
        .onAppear {
            Task {
                await loadComments()
                loadSocialData()
            }
        }
    }
    
    private var headerRow: some View {
        HStack(alignment: .top, spacing: 8) {
            if let url = profile?.avatar_url {
                ProfileAvatar(avatarUrl: url, size: 40)
            }
            VStack(alignment: .leading) {
                Text(profile?.displayName ?? profile?.username ?? "Unknown")
                    .font(.headline)
                Text("@" + (profile?.username ?? ""))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
            // Ellipsis menu for post options
            Button {
                print("🐛 [DiscoveryDetailView] Three-dot menu tapped")
                print("🐛   Is current user creator: \(isCurrentUserCreator)")
                showOptionsSheet = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20))
                    .foregroundColor(.primary)
            }
        }
    }
    
    private var likeButton: some View {
        Button(action: toggleLike) {
            HStack(spacing: 6) {
                Image(systemName: isLiked ? "heart.fill" : "heart")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(isLiked ? .red : .primary)
                if likeCount > 0 {
                    Text("\(likeCount)")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(isLiked ? .red : .primary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
            .scaleEffect(1.0)
            .animation(.easeInOut(duration: 0.1), value: isLiked)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private var commentButton: some View {
        Button(action: { showComments = true }) {
            HStack(spacing: 6) {
                Image(systemName: "message")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.primary)
                if commentCount > 0 {
                    Text("\(commentCount)")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.primary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private var shareButton: some View {
        Button(action: { showShareSheet = true }) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.clear, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private func toggleLike() {
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
    }
    
    private func deleteDiscovery() {
        print("🐛 [DiscoveryDetailView] deleteDiscovery called for discovery: \(discovery.id)")
        
        // Immediately notify for UI updates
        NotificationCenter.default.post(name: .discoveryDeleted, object: discovery.id)
        print("🐛 [DiscoveryDetailView] Posted discoveryDeleted notification")
        
        Task {
            do {
                print("🐛 [DiscoveryDetailView] Starting backend deletion")
                try await DiscoveryService.shared.deleteDiscovery(discoveryId: discovery.id)
                print("🐛 [DiscoveryDetailView] Backend deletion successful")
                await MainActor.run {
                    print("🐛 [DiscoveryDetailView] Dismissing view")
                    dismiss()
                }
            } catch {
                print("🐛 [DiscoveryDetailView] Error deleting discovery: \(error)")
                // If deletion fails, we should probably show an error or refresh
                await MainActor.run {
                    print("🐛 [DiscoveryDetailView] Dismissing view after error")
                    dismiss()
                }
            }
        }
    }

    private func loadSocialData() {
        Task {
            await loadCommentCount()
            // TODO: Add like count loading for discoveries when backend supports it
        }
    }

    private func loadCommentCount() async {
        // For now, discoveries don't have comments in the backend
        // This is a placeholder for future implementation
        await MainActor.run { commentCount = 0 }
    }

    // MARK: - Discovery Pill (re-used style)
    private var discoveryPill: some View {
        Text("DISCOVERY")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                LinearGradient(colors: [Color.purple, Color.indigo], startPoint: .top, endPoint: .bottom)
            )
            .clipShape(Capsule())
    }
    
    // MARK: - Reply Composer
    private var replyComposerView: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                if let currentUser = authViewModel.profile {
                    ProfileAvatar(avatarUrl: currentUser.avatar_url, size: 32)
                }
                TextField("Post your reply...", text: $newComment, axis: .vertical)
                    .textFieldStyle(PlainTextFieldStyle())
                    .focused($isInputFocused)
                    .lineLimit(1...4)
                Button("Post") {
                    Task { await postComment() }
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .foregroundColor(.blue)
                .appTextStyle(.body)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
        }
    }
    
    // MARK: - Load & Post Comments
    private func loadComments() async {
        do {
            let loaded = try await DiscoveryCommentService.shared.fetchComments(for: discovery.id)
            await MainActor.run {
                comments = loaded
                commentCount = loaded.count
            }
        } catch {
            print("Error loading comments: \(error)")
        }
    }
    private func postComment() async {
        let content = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        do {
            let _ = try await DiscoveryCommentService.shared.addComment(discoveryId: discovery.id, content: content, parentId: replyTarget?.id)
            await MainActor.run {
                newComment = ""
                replyTarget = nil
                isInputFocused = false
            }
            await loadComments()
        } catch {
            print("Error posting comment: \(error)")
        }
    }
}

#if DEBUG
struct DiscoveryDetailView_Previews: PreviewProvider {
    static var previews: some View {
        let dummy = Discovery(
            id: UUID().uuidString,
            userId: UUID().uuidString,
            itemType: "song",
            itemId: UUID().uuidString,
            title: "Sample Song",
            artist: "Artist",
            album: "Album",
            message: "You have to check this out!",
            metadata: nil,
            createdAt: Date(),
            user: nil
        )
        DiscoveryDetailView(discovery: dummy, profile: nil)
    }
}
#endif 