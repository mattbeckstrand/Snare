import SwiftUI

struct ConversationThreadView: View {
    @StateObject var viewModel: ConversationThreadViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedReviewForDetail: UserFavorite? = nil

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if viewModel.hasMore {
                            HStack {
                                if viewModel.isLoadingMore {
                                    ProgressView().scaleEffect(0.8)
                                }
                                Button(action: { viewModel.loadMore() }) {
                                    Text(viewModel.isLoadingMore ? "Loading…" : "Load earlier messages")
                                        .font(.footnote)
                                }
                                .disabled(viewModel.isLoadingMore)
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }
                        ForEach(viewModel.messages) { msg in
                            MessageBubble(
                                message: msg,
                                selectedSong: $selectedSongForDetail,
                                selectedReview: $selectedReviewForDetail
                            )
                            .id(msg.id)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                }
                .onChange(of: viewModel.messages.count) { _ in
                    if let last = viewModel.messages.last {
                        // Avoid heavy animation on initial large loads
                        if viewModel.messages.count < 60 {
                            withAnimation {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        } else {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            composer
        }
        .navigationTitle(viewModel.otherParticipant?.displayName ?? viewModel.otherParticipant?.username ?? threadTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel.load() }
        .onDisappear { viewModel.stopRealtime() }
        .background(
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

                // Hidden navigation links for DM attachment taps
                NavigationLink(
                    destination: Group {
                        if let song = selectedSongForDetail {
                            NewSongDetailView(song: song)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedSongForDetail != nil },
                        set: { if !$0 { selectedSongForDetail = nil } }
                    )
                ) { EmptyView() }
                .hidden()

                NavigationLink(
                    destination: Group {
                        if let review = selectedReviewForDetail {
                            ReviewDetailView(favorite: review, profile: review.user)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedReviewForDetail != nil },
                        set: { if !$0 { selectedReviewForDetail = nil } }
                    )
                ) { EmptyView() }
                .hidden()
            }
        )
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message", text: $viewModel.draft, axis: .vertical)
                    .tint(.blue)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(UIColor.secondarySystemBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.primary.opacity(0.06), lineWidth: 0.5)
                    )
                    .lineLimit(1...5)
                Button(action: viewModel.send) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(10)
                        .background(Circle().fill(Color.accentColor.opacity(viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.3 : 1.0)))
                        .foregroundColor(.white)
                }
                .disabled(viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.ultraThinMaterial)
        .overlay(
            Rectangle()
                .fill(Color.primary.opacity(0.06))
                .frame(height: 0.5)
                .frame(maxHeight: .infinity, alignment: .top), alignment: .top
        )
    }
}

private extension ConversationThreadView {
    var threadTitle: String { "Chat" }
}

private struct MessageBubble: View {
    let message: DirectMessage
    @Binding var selectedSong: Song?
    @Binding var selectedReview: UserFavorite?
    var isMine: Bool {
        guard let myId = AuthService.shared.session?.user.id.uuidString else { return false }
        return myId.lowercased() == message.senderId.lowercased()
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMine {
                Spacer(minLength: 48)
                bubble
            } else {
                AvatarDot()
                bubble
                Spacer(minLength: 48)
            }
        }
    }

    @ViewBuilder private var bubble: some View {
        VStack(alignment: isMine ? .trailing : .leading, spacing: 6) {
            // Attachment (song) if present
            if message.messageType == "song", let song = message.attachment?.song?.toSong() {
                SongRow(
                    song: song,
                    timestamp: nil,
                    source: nil,
                    onAlbumArtTapped: { selectedSong = song },
                    onRowTapped: { selectedSong = song }
                )
                .padding(.bottom, 2)
            }
            // Attachment (review) if present
            if message.messageType == "review", let review = message.attachment?.review {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 12) {
                        let albumName = review.album ?? review.title ?? ""
                        let artistName = review.artist ?? ""
                        if !albumName.isEmpty || !artistName.isEmpty {
                            ArtworkView(item: .album(name: albumName, artist: artistName, url: review.artworkUrl))
                                .frame(width: 50, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        } else {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.gray.opacity(0.15))
                                .frame(width: 50, height: 50)
                                .overlay(Image(systemName: "music.note").foregroundColor(.secondary))
                        }

                        // Texts
                        VStack(alignment: .leading, spacing: 2) {
                            Text(review.title ?? "Unknown")
                                .font(.subheadline).fontWeight(.semibold)
                                .lineLimit(1)
                            if let artist = review.artist, !artist.isEmpty {
                                Text(artist).font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
                            if let rating = review.rating, rating > 0 {
                                HStack(spacing: 2) {
                                    ForEach(0..<5, id: \.self) { idx in
                                        let val = Double(idx) + 1
                                        Image(systemName: rating >= val ? "star.fill" : (rating >= val - 0.5 ? "star.leadinghalf.filled" : "star"))
                                            .font(.system(size: 10))
                                            .foregroundColor(.yellow)
                                    }
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    if let snippet = review.snippet, !snippet.isEmpty {
                        Text(snippet)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .lineLimit(3)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.gray.opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 0.5)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    if let reviewId = UUID(uuidString: review.id) {
                        Task {
                            if let full = try? await UnifiedReviewService.shared.fetchReviewById(reviewId) {
                                await MainActor.run { selectedReview = full }
                            }
                        }
                    }
                }
                .padding(.bottom, 2)
            }
            // Message text
            if !message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(message.content)
                    .padding(12)
                    .background(
                        ZStack {
                            if isMine {
                                LinearGradient(colors: [Color.accentColor.opacity(0.95), Color.accentColor.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            } else {
                                Color.gray.opacity(0.15)
                            }
                        }
                    )
                    .foregroundColor(isMine ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(isMine ? 0.0 : 0.06), lineWidth: isMine ? 0 : 0.5)
                    )
                    .shadow(color: isMine ? Color.accentColor.opacity(0.25) : Color.black.opacity(0.05), radius: 8, x: 0, y: 3)
            }
            Text(Self.timestampFormatter.string(from: message.timestamp))
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private static let timestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()
}

private struct AvatarDot: View {
    var body: some View {
        Circle()
            .fill(Color.gray.opacity(0.25))
            .overlay { Image(systemName: "person.fill").font(.caption).foregroundColor(.secondary) }
            .frame(width: 28, height: 28)
    }
}

// Lightweight async artwork loader used as a fallback when attachment lacks artworkUrl
private struct AsyncArtworkView: View {
    let album: String
    let artist: String
    @State private var urlString: String = ""

    var body: some View {
        Group {
            if let url = URL(string: urlString), !urlString.isEmpty {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(1, contentMode: .fill)
                    case .empty, .failure:
                        Color.gray.opacity(0.2)
                    @unknown default:
                        Color.gray.opacity(0.2)
                    }
                }
            } else {
                Color.gray.opacity(0.2)
                    .task {
                        if let resolved = await ArtworkService.shared.resolveAlbumArtworkURL(albumName: album, artistName: artist, existingUrl: nil, size: CGSize(width: 300, height: 300)) {
                            urlString = resolved.absoluteString
                        }
                    }
            }
        }
    }
}

#Preview {
    ConversationThreadView(viewModel: ConversationThreadViewModel(conversationId: "demo"))
}


