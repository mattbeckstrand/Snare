import SwiftUI

struct ConversationThreadView: View {
    @StateObject var viewModel: ConversationThreadViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: String? = nil
    @State private var selectedReviewForDetail: UserFavorite? = nil
    @State private var profileToShow: UUID? = nil
    @State private var isProfileActive: Bool = false
    @State private var showingSongPicker: Bool = false
    @State private var showingAlbumPicker: Bool = false
    @State private var showingArtistPicker: Bool = false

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
                        ForEach(Array(viewModel.messages.enumerated()), id: \.element.id) { index, msg in
                            if index == 0 || Self.isDifferentDay(viewModel.messages[index - 1].timestamp, msg.timestamp) {
                                DaySeparator(date: msg.timestamp)
                                    .padding(.vertical, 6)
                            }
                            MessageBubble(
                                message: msg,
                                selectedSong: $selectedSongForDetail,
                                selectedAlbum: $selectedAlbumForDetail,
                                selectedArtistName: $selectedArtistForDetail,
                                selectedReview: $selectedReviewForDetail,
                                otherAvatarUrl: viewModel.otherParticipant?.avatar_url,
                                otherUserId: viewModel.otherParticipant?.id
                            )
                            .id(msg.id)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                }
                .scrollIndicators(.hidden)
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
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    if let p = viewModel.otherParticipant {
                        Button(action: {
                            if let uuid = UUID(uuidString: p.id) {
                                profileToShow = uuid
                                isProfileActive = true
                            }
                        }) {
                            HStack(spacing: 8) {
                                ProfileAvatar.small(avatarUrl: p.avatar_url, userId: p.id)
                                    .frame(width: 28, height: 28)
                                Text(p.displayName ?? p.username ?? "")
                                    .font(.headline)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    } else {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color.gray.opacity(0.25))
                                .frame(width: 28, height: 28)
                            Text("Messages")
                                .font(.headline)
                                .redacted(reason: .placeholder)
                        }
                    }
                }
            }
        }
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
                        if let album = selectedAlbumForDetail {
                            AlbumDetailView(album: album)
                        } else { EmptyView() }
                    },
                    isActive: Binding(
                        get: { selectedAlbumForDetail != nil },
                        set: { if !$0 { selectedAlbumForDetail = nil } }
                    )
                ) { EmptyView() }
                .hidden()

                NavigationLink(
                    destination: Group {
                        if let artistName = selectedArtistForDetail {
                            ArtistDetailView(artistName: artistName)
                        } else { EmptyView() }
                    },
                    isActive: Binding(
                        get: { selectedArtistForDetail != nil },
                        set: { if !$0 { selectedArtistForDetail = nil } }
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

                NavigationLink(
                    destination: Group {
                        if let uid = profileToShow {
                            ProfileNavigationHelper.profileView(for: uid, showCustomNavBar: true)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: $isProfileActive
                ) { EmptyView() }
                .hidden()
            }
        )
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let song = viewModel.attachedSong {
                HStack(spacing: 8) {
                    SongRow(song: song, isSelected: true)
                    Button(action: { viewModel.attachedSong = nil }) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 4)
                .transition(.snareFade)
            } else if let album = viewModel.attachedAlbum {
                HStack(spacing: 8) {
                    AsyncImage(url: URL(string: album.artworkUrl)) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: { Color.gray.opacity(0.2) }
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(album.title).font(.subheadline).fontWeight(.semibold).lineLimit(1)
                        Text(album.artist).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button(action: { viewModel.attachedAlbum = nil }) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 4)
                .transition(.snareFade)
            } else if let artist = viewModel.attachedArtist {
                HStack(spacing: 8) {
                    AsyncImage(url: URL(string: artist.artworkURL ?? "")) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: { Color.gray.opacity(0.2) }
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(artist.name).font(.subheadline).fontWeight(.semibold).lineLimit(1)
                        Text("Artist").font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(action: { viewModel.attachedArtist = nil }) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 4)
                .transition(.snareFade)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    Button(action: { showingSongPicker = true }) { Label("Song", systemImage: "music.note") }
                    Button(action: { showingAlbumPicker = true }) { Label("Album", systemImage: "opticaldisc") }
                    Button(action: { showingArtistPicker = true }) { Label("Artist", systemImage: "person.crop.square") }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(
                            Circle()
                                .fill(Color.accentColor)
                        )
                        .shadow(color: Color.accentColor.opacity(0.10), radius: 2, x: 0, y: 1)
                }
                .sheet(isPresented: $showingSongPicker) {
                    SongSearchSheet(selectedSong: Binding(get: { viewModel.attachedSong }, set: { viewModel.attachedSong = $0 }))
                }
                .sheet(isPresented: $showingAlbumPicker) {
                    SongSearchSheet(
                        selectedSong: Binding(get: { viewModel.attachedSong }, set: { viewModel.attachedSong = $0 }),
                        allowRecent: false,
                        onAlbumSelected: { album in viewModel.attachedAlbum = album },
                        albumsOnly: true
                    )
                }
                .sheet(isPresented: $showingArtistPicker) {
                    ArtistSearchSheet(selectedArtist: Binding(get: { viewModel.attachedArtist }, set: { viewModel.attachedArtist = $0 }))
                }
                .onChange(of: viewModel.attachedSong) { newValue in if newValue != nil { showingSongPicker = false } }
                .onChange(of: viewModel.attachedAlbum) { newValue in if newValue != nil { showingAlbumPicker = false } }
                .onChange(of: viewModel.attachedArtist) { newValue in if newValue != nil { showingArtistPicker = false } }

                TextField("Message", text: $viewModel.draft, axis: .vertical)
                    .tint(.blue)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(UIColor.secondarySystemFill))
                    )
                    .lineLimit(1...5)
                    .animation(.spring(response: 0.25, dampingFraction: 0.9), value: viewModel.draft)

                Button(action: viewModel.send) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(10)
                        .background(Circle().fill(Color.accentColor.opacity((viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.attachedSong == nil && viewModel.attachedAlbum == nil && viewModel.attachedArtist == nil) ? 0.3 : 1.0)))
                        .foregroundColor(.white)
                }
                .disabled(viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.attachedSong == nil && viewModel.attachedAlbum == nil && viewModel.attachedArtist == nil)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(Color.clear)
    }
}

private extension ConversationThreadView {
    var threadTitle: String { "Chat" }

    static func isDifferentDay(_ a: Date, _ b: Date) -> Bool {
        let cal = Calendar.current
        let c1 = cal.dateComponents([.year, .month, .day], from: a)
        let c2 = cal.dateComponents([.year, .month, .day], from: b)
        return c1.year != c2.year || c1.month != c2.month || c1.day != c2.day
    }
}

private struct MessageBubble: View {
    let message: DirectMessage
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtistName: String?
    @Binding var selectedReview: UserFavorite?
    let otherAvatarUrl: String?
    let otherUserId: String?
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
                IncomingAvatar(avatarUrl: otherAvatarUrl, userId: otherUserId)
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
            // Attachment (album) if present
            if message.messageType == "album", let album = message.attachment?.album {
                HStack(alignment: .center, spacing: 12) {
                    AsyncImage(url: URL(string: album.artworkUrl)) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: { Color.gray.opacity(0.2) }
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(album.title)
                            .font(.subheadline).fontWeight(.semibold)
                            .lineLimit(1)
                        Text(album.artist)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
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
                .onTapGesture { selectedAlbum = album.toAlbum() }
                .padding(.bottom, 2)
            }
            // Attachment (artist) if present
            if message.messageType == "artist", let artist = message.attachment?.artist {
                HStack(alignment: .center, spacing: 12) {
                    AsyncImage(url: URL(string: artist.artworkURL ?? "")) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: { Color.gray.opacity(0.2) }
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(artist.name)
                            .font(.subheadline).fontWeight(.semibold)
                            .lineLimit(1)
                        Text("Artist")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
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
                .onTapGesture { selectedArtistName = artist.name }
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
                    .background(isMine ? Color.accentColor : Color(UIColor.secondarySystemBackground))
                    .foregroundColor(isMine ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(isMine ? 0.0 : 0.08), lineWidth: isMine ? 0 : 0.5)
                    )
                    .shadow(color: isMine ? Color.accentColor.opacity(0.10) : Color.black.opacity(0.02), radius: isMine ? 2 : 1, x: 0, y: 1)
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

private struct IncomingAvatar: View {
    let avatarUrl: String?
    let userId: String?
    var body: some View {
        Group {
            if let id = userId {
                ProfileAvatar.small(avatarUrl: avatarUrl, userId: id)
            } else {
                Circle()
                    .fill(Color.gray.opacity(0.25))
                    .overlay { Image(systemName: "person.fill").font(.caption).foregroundColor(.secondary) }
            }
        }
        .frame(width: 28, height: 28)
    }
}

private struct DaySeparator: View {
    let date: Date
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()
    var label: String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        return Self.formatter.string(from: date)
    }
    var body: some View {
        HStack {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5)
            Text(label).font(.caption).foregroundColor(.secondary)
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5)
        }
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


