import SwiftUI
import Kingfisher

/// Twitter-style detailed view of a single review.
struct ReviewDetailView: View {
    @State private var favorite: UserFavorite
    let profile: Profile?
    var autoFocus: Bool = false
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedProfileForNavigation: UUID? = nil

    // Social state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false
    @State private var showComments = false
    @State private var showShareSheet = false
    @State private var showActionSheet = false
    @State private var targetCommentId: UUID? = nil
    @State private var showReportSheet = false
    @State private var showLikersSheet = false
    @State private var isEditing = false
    // Simplified: rely on centralized ArtworkView for artist images
    @State private var showDeleteConfirmation = false
    @State private var showSuccessAlert = false
    
    // Animation state for deletion
    @State private var isDeleting = false
    @State private var deleteScale: CGFloat = 1.0
    @State private var deleteRotation: Double = 0.0
    @State private var deleteOpacity: Double = 1.0

    // Inline comments & composer
    // Comments arrays for reviews and discoveries
    @State private var comments: [ReviewComment] = []
    @State private var discoveryComments: [DiscoveryComment] = []
    @State private var newComment: String = ""
    @State private var replyTarget: ReviewComment? = nil
    @State private var commentToReplyInSheet: IdentifiableComment?
    @State private var navigateToThread: IdentifiableComment?
    @FocusState private var isInputFocused: Bool
    @State private var isLoadingLike = false
    @State private var attachedSongs: [Song] = []
    @State private var isOpeningSongId: UUID? = nil
    @State private var showOriginalOverlay = false



    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared
    @StateObject private var reviewService = UnifiedReviewService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared

    private let isDiscovery: Bool
    private var customReviewTitle: String? {
        guard let meta = favorite.itemMetadata, let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let t = json["reviewTitle"] as? String, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return t
    }

    private var editedAtDate: Date? {
        guard let meta = favorite.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let edited = json["editedAt"] as? String else { return nil }
        return ISO8601DateFormatter().date(from: edited)
    }

    private var editedLabel: String? {
        guard let date = editedAtDate else { return nil }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return "Edited " + f.localizedString(for: date, relativeTo: Date())
    }

    private var previousReviewText: String? {
        guard let meta = favorite.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let prev = json["previousReview"] as? String, !prev.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return prev
        }
        return nil
    }

    init(favorite: UserFavorite, profile: Profile?, autoFocus: Bool = false, targetCommentId: UUID? = nil) {
        self._favorite = State(initialValue: favorite)
        self.profile = profile
        self.autoFocus = autoFocus
        self.isDiscovery = false
        self._targetCommentId = State(initialValue: targetCommentId)
    }

    init(discovery: Discovery, profile: Profile?, autoFocus: Bool = false, targetCommentId: UUID? = nil) {
        let fakeFavorite = UserFavorite(
            id: discovery.id,
            userId: discovery.userId,
            itemType: discovery.itemType,
            itemId: discovery.itemId,
            displayOrder: 0,
            createdAt: discovery.createdAt,
            itemMetadata: discovery.metadata,
            title: discovery.title,
            artist: discovery.artist,
            album: discovery.album,
            review: discovery.message,
            rating: nil,
            user: profile,
            song: nil
        )
        self._favorite = State(initialValue: fakeFavorite)
        self.profile = profile
        self.autoFocus = autoFocus
        self.isDiscovery = true
    }

    var body: some View {
        VStack(spacing: 0) {
            // Custom back button with padding
            HStack {
                FrostedIconButton(systemName: "chevron.left", action: { dismiss() })
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
            
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        postHeader
                        postBody
                        postMetadata
                        // Comments appear after attachments; attachments moved into body
                        socialActionsBar

                        // View Likers
                        if likeCount > 0 {
                            Button(action: { showLikersSheet = true }) {
                                Text("Liked by **\(likeCount)** \(likeCount == 1 ? "person" : "people")")
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.top, 2)
                        }
                        Divider()
                        repliesSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                }
                .refreshable {
                    await forceRefreshComments()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ScrollToComment"))) { notification in
                    if let commentId = notification.object as? UUID {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            withAnimation {
                                scrollProxy.scrollTo(commentId, anchor: .center)
                            }
                        }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CommentAdded"))) { _ in
                    Task {
                        await forceRefreshComments()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CommentDeleted"))) { _ in
                    Task {
                        await forceRefreshComments()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DiscoveryCommentAdded"))) { _ in
                    Task {
                        await forceRefreshComments()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DiscoveryCommentDeleted"))) { _ in
                    Task {
                        await forceRefreshComments()
                    }
                }
            }
            .safeAreaInset(edge: .bottom, content: {
                replyComposerView
            })
        }
        .background(Color(.systemBackground))
        .navigationBarHidden(true)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            // Set sheet context flag
            DeepLinkService.shared.isInSheetContext = true
            
            Task {
                // Tip #2 - run in parallel
                // Always fetch fresh comments when entering detail view
                async let commentsTask = forceRefreshComments()
                async let socialTask = loadSocialData()
                async let attachmentsTask = loadAttachments()
                await commentsTask
                await socialTask
                await attachmentsTask
                if autoFocus {
                    await MainActor.run { isInputFocused = true }
                }
                
                // Handle target comment ID for inline scrolling
                if targetCommentId != nil {
                    // Add a small delay to ensure the view is stable and comments are loaded
                    try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                    await MainActor.run {
                        // Scroll to the target comment in the inline view
                        NotificationCenter.default.post(name: NSNotification.Name("ScrollToComment"), object: targetCommentId)
                        // Remove highlight after 2 seconds
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            // The highlighting will be handled by the isHighlighted parameter
                        }
                    }
                }
                
                // Update social state manager with current state
                await MainActor.run {
                    if isDiscovery {
                        socialStateManager.updateDiscoveryState(
                            for: favorite.id.uuidString,
                            state: SocialStateManager.SocialState(
                                isLiked: isLiked,
                                likeCount: likeCount,
                                isReposted: isReposted,
                                repostCount: repostCount,
                                commentCount: commentCount
                            )
                        )
                    } else {
                        socialStateManager.updateReviewState(
                            for: favorite.id.uuidString,
                            state: SocialStateManager.SocialState(
                                isLiked: isLiked,
                                likeCount: likeCount,
                                isReposted: isReposted,
                                repostCount: repostCount,
                                commentCount: commentCount
                            )
                        )
                    }
                }
            }
        }
        .onDisappear {
            // Clear sheet context flag
            DeepLinkService.shared.isInSheetContext = false
        }
        .onReceive(DeepLinkService.shared.$shouldDismissCurrentSheet) { shouldDismiss in
            if shouldDismiss {
                DeepLinkService.shared.shouldDismissCurrentSheet = false
                dismiss()
            }
        }
                    .sheet(item: $commentToReplyInSheet) { (comment: IdentifiableComment) in
                ThreadedReplySheet(
                    review: favorite,
                    parentComment: comment.comment as Codable,
                    currentUserProfile: authViewModel.profile,
                    onPost: { newReply in
                        Task {
                            await forceRefreshComments()
                            // After posting, set the parent comment to trigger navigation
                            self.navigateToThread = comment
                        }
                    }
                )
            }
        .swipeToGoBack()
        .confirmationDialog("Options", isPresented: $showActionSheet, titleVisibility: .hidden) {
            if isCurrentUserPost {
                if !isDiscovery {
                    Button("Edit") { isEditing = true }
                }
                Button("Delete", role: .destructive) { showDeleteConfirmation = true }
            } else {
                Button("Report", action: reportPost)
            }
            Button("Cancel", role: .cancel) {}
        }
        .fullScreenCover(isPresented: $isEditing) {
            Group {
                if favorite.itemType == "song", let song = favorite.toSong() {
                    UnifiedReviewView.create(for: song, isPresented: $isEditing, onSuccess: {
                        refreshFavorite()
                    }, prefillFavorite: favorite)
                } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                    UnifiedReviewView.create(for: album, isPresented: $isEditing, onSuccess: {
                        refreshFavorite()
                    }, prefillFavorite: favorite)
                } else if favorite.itemType == "artist", let artistName = favorite.title {
                    UnifiedReviewView.create(for: artistName, isPresented: $isEditing, onSuccess: {
                        refreshFavorite()
                    }, prefillFavorite: favorite)
                }
            }
        }

        // Comments are now shown inline in the repliesSection
        .sheet(isPresented: $showReportSheet) {
            if isDiscovery {
                // Convert the fake favorite back to a Discovery for reporting
                let discovery = Discovery(
                    id: favorite.id,
                    userId: favorite.userId,
                    itemType: favorite.itemType,
                    itemId: favorite.itemId,
                    title: favorite.title,
                    artist: favorite.artist,
                    album: favorite.album,
                    message: favorite.review,
                    metadata: favorite.itemMetadata,
                    createdAt: favorite.createdAt,
                    user: profile
                )
                ReportDiscoverySheet(
                    discovery: discovery,
                    onDismiss: {
                        showReportSheet = false
                    }
                )
            } else {
                ReportReviewSheet(
                    review: favorite,
                    onDismiss: {
                        showReportSheet = false
                    }
                )
            }
        }
        .sheet(isPresented: $showLikersSheet) {
            ReviewLikersSheet(reviewId: favorite.id)
        }
        .sheet(isPresented: $showShareSheet) {
            NativeShareSheet(
                favorite: favorite,
                profile: favorite.user,
                onDismiss: {
                    showShareSheet = false
                },
                onShareToDMs: { recipient in
                    // Handle DM sharing for review details if needed
                }
            )
            .presentationDetents([.fraction(0.35), .medium, .large])
            .presentationDragIndicator(.hidden)
        }
        .alert("Delete Review", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                animatedDelete()
            }
        } message: {
            Text("Are you sure you want to delete this review? This action cannot be undone.")
        }
        .alert("Review Deleted", isPresented: $showSuccessAlert) {
            Button("OK") {}
        } message: {
            Text("Your review has been successfully deleted.")
        }
        // Bubble burst animation modifiers
        .scaleEffect(deleteScale)
        .rotationEffect(.degrees(deleteRotation))
        .opacity(deleteOpacity)
        .background(
            // Hidden navigation link
            NavigationLink(
                destination: navigateToThread.map {
                    CommentDetailView(
                        comment: $0.comment,
                        parent: isDiscovery ? .discovery(id: favorite.id.uuidString) : .review(id: favorite.id.uuidString),
                        autoFocus: true
                    )
                },
                isActive: Binding(
                    get: { navigateToThread != nil },
                    set: { isActive in
                        if !isActive { navigateToThread = nil }
                    }
                )
            ) { EmptyView() }
        )
        // Original text overlay when tapping the Edited label
        .overlay(alignment: .center) {
            if showOriginalOverlay, let original = previousReviewText {
                ZStack {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .onTapGesture { withAnimation { showOriginalOverlay = false } }
                    VStack(spacing: 12) {
                        HStack {
                            Text("Original")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button(action: { withAnimation { showOriginalOverlay = false } }) {
                                Image(systemName: "xmark")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.bottom, 2)
                        ScrollView {
                            if let attr = try? AttributedString(markdown: original) {
                                Text(attr)
                                    .foregroundColor(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(original)
                                    .foregroundColor(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .frame(maxHeight: 280)
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(.systemBackground))
                            .shadow(color: Color.black.opacity(0.2), radius: 16, x: 0, y: 6)
                    )
                    .padding(.horizontal, 24)
                }
                .transition(.opacity)
            }
        }
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
        }
    }

    // MARK: - Attachments Rendering (Mentions)
    @ViewBuilder
    private var attachmentsMentions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Favorite tracks")
                .font(.system(size: 15, weight: .semibold))
            // Horizontal scroller of compact chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(attachedSongs, id: \.id) { song in
                        NavigationLink(destination: NewSongDetailView(song: song)) {
                            HStack(spacing: 6) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .bold))
                                Text(song.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(.systemGray6)))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.top, 2)
    }

    private func openAttachment(_ song: Song) async {
        await MainActor.run { isOpeningSongId = song.id }
        let result = await CrossPlatformLinkService.shared.getSongLink(for: song)
        if let url = result.url {
            await MainActor.run { UIApplication.shared.open(url) }
        }
        await MainActor.run { isOpeningSongId = nil }
    }

    private func openAllAttachmentsInAppleMusic() async {
        guard !attachedSongs.isEmpty else { return }
        // Prefer Apple Music links when available; fall back to cross-platform for each
        for song in attachedSongs {
            if let id = song.appleMusicId, id.range(of: "^\\d{7,12}$", options: .regularExpression) != nil {
                if let region = Locale.current.region?.identifier.lowercased(),
                   let url = URL(string: "https://music.apple.com/\(region)/song/\(id)") {
                    await MainActor.run { UIApplication.shared.open(url) }
                    return
                }
            }
        }
        // If none have direct Apple IDs, open the first via cross-platform as a fallback
        if let first = attachedSongs.first {
            await openAttachment(first)
        }
    }

    private func loadAttachments() async {
        // Applies to album and artist reviews; first try relational table, fallback to legacy JSONB
        guard favorite.itemType == "album" || favorite.itemType == "artist" else { return }
        // Prefer new relational attachments (retry once after small delay to account for eventual consistency)
        var relationalSongs = await reviewService.fetchAttachedSongsByReviewId(favorite.id)
        if relationalSongs.isEmpty {
            try? await Task.sleep(nanoseconds: 250_000_000) // 250ms
            relationalSongs = await reviewService.fetchAttachedSongsByReviewId(favorite.id)
        }
        if !relationalSongs.isEmpty { await MainActor.run { self.attachedSongs = relationalSongs }; return }
        // Legacy fallback: read from item_metadata.attachedSongIds
        guard let meta = favorite.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let idStrings = json["attachedSongIds"] as? [String] else { return }
        let ids = idStrings.compactMap { UUID(uuidString: $0) }
        guard !ids.isEmpty else { return }
        do {
            let songs = try await SupabaseService.shared.fetchSongsByIdsOrdered(ids)
            await MainActor.run { self.attachedSongs = songs }
        } catch {
        }
    }

    private func refreshFavorite() {
        Task {
            do {
                if let updated = try await reviewService.fetchReviewById(favorite.id) {
                    await MainActor.run { self.favorite = updated }
                    // Reload attachments in case metadata changed during edit
                    await loadAttachments()
                } else {
                    // Fallback: fetch by item identity
                    if favorite.itemType == "song", let song = favorite.toSong() {
                        if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                           let latest = try await reviewService.fetchReviewsForSong(song, limit: 1).first(where: { $0.userId.lowercased() == currentUserId.lowercased() }) {
                            await MainActor.run { self.favorite = latest }
                            await loadAttachments()
                        }
                    } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                        if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                           let latest = try await reviewService.fetchReviewsForAlbum(album, limit: 1).first(where: { $0.userId.lowercased() == currentUserId.lowercased() }) {
                            await MainActor.run { self.favorite = latest }
                            await loadAttachments()
                        }
                    } else if favorite.itemType == "artist", let artistName = favorite.title {
                        if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                           let latest = try await reviewService.fetchReviewsForArtist(artistName, limit: 1).first(where: { $0.userId.lowercased() == currentUserId.lowercased() }) {
                            await MainActor.run { self.favorite = latest }
                            await loadAttachments()
                        }
                    }
                }
            } catch {
            }
        }
    }
    
    // MARK: - Post Components
    private var postHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            if let profile = profile, let userID = UUID(uuidString: profile.id) {
                Button(action: {
                    selectedProfileForNavigation = userID
                }) {
                    HStack(alignment: .top, spacing: 12) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 48)
                        
                        VStack(alignment: .leading) {
                            Text(profile.displayName ?? "User")
                                .font(.system(size: 17, weight: .semibold))
                            if let username = profile.username {
                                Text("@\(username)")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ProfileAvatar(avatarUrl: profile?.avatar_url, size: 48)
                    
                    VStack(alignment: .leading) {
                        Text(profile?.displayName ?? "User")
                            .font(.system(size: 17, weight: .semibold))
                        if let username = profile?.username {
                            Text("@\(username)")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            Spacer()
            Button(action: { showActionSheet = true }) {
                Image(systemName: "ellipsis")
                    .foregroundColor(.secondary)
            }
            .padding(.trailing, 4)
        }
    }

    @ViewBuilder
    private var postBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Title / Artist / Album information
            VStack(alignment: .leading, spacing: 2) {
                if favorite.itemType == "album" {
                    // Show album title and artist only
                    if let albumTitle = favorite.title, !albumTitle.isEmpty {
                        Text(albumTitle)
                            .font(.system(size: 20, weight: .bold))
                    }
                    if let artist = favorite.artist, !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.secondary)
                    }
                } else if favorite.itemType == "artist" {
                    // Show only the artist name
                    if let artistName = favorite.artist ?? favorite.title, !artistName.isEmpty {
                        Text(artistName)
                            .font(.system(size: 20, weight: .bold))
                    }
                } else {
                    // Default (song) – show title, artist, and album
                    if let title = favorite.title, !title.isEmpty {
                        Text(title)
                            .font(.system(size: 20, weight: .bold))
                    }
                    if let artist = favorite.artist, !artist.isEmpty {
                        Text(artist)
                            .appTextStyle(.secondary)
                    }
                    if let album = favorite.album, !album.isEmpty {
                        Text(album)
                            .appTextStyle(.secondary)
                    }
                }
            }
            
            // Artwork image
            artworkView
            
            // Rating stars or discovery pill
            if isDiscovery {
                ratingRow
            } else if let rating = favorite.rating, rating > 0 {
                ratingRow
            }
            
            // Review text
            if let reviewText = favorite.review, !reviewText.isEmpty {
                if let t = customReviewTitle {
                    Text(t)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.primary)
                }
                if let attributed = try? AttributedString(markdown: reviewText) {
                    Text(attributed)
                        .lineSpacing(4)
                } else {
                    Text(reviewText)
                        .appTextStyle(.secondary)
                        .lineSpacing(4)
                }
            }
            // Mentions of attached songs below commentary
            if !attachedSongs.isEmpty {
                attachmentsMentions
            }
        }
    }

    private var songInfo: some View {
        HStack(spacing: 12) {
            artworkView
                .frame(width: 80, height: 80)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(favorite.title ?? "Song Title")
                    .font(.headline)
                Text(favorite.artist ?? "Artist Name")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if let rating = favorite.rating, rating > 0 {
                    ratingRow
                }
            }
            Spacer()
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private var postMetadata: some View {
        Group {
            if let edited = editedAtDate {
                Button(action: { withAnimation { showOriginalOverlay = true } }) {
                    HStack(spacing: 6) {
                        Text("Last edited " + edited.formatted(date: .omitted, time: .shortened))
                        Text("· " + edited.formatted(date: .numeric, time: .omitted))
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(previousReviewText == nil)
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
            } else {
                HStack(spacing: 6) {
                    Text(favorite.createdAt.formatted(date: .omitted, time: .shortened))
                    Text("· " + favorite.createdAt.formatted(date: .long, time: .omitted))
                }
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
            }
        }
    }

    private var socialActionsBar: some View {
        HStack(spacing: 0) {
            actionButton(systemName: "message", count: commentCount) {
                isInputFocused = true
            }
            Spacer()
                            actionButton(systemName: "arrow.triangle.2.circlepath", count: repostCount, isLiked: isReposted, action: toggleRepost, toggledColor: .blue)
            Spacer()
            actionButton(systemName: "heart", count: likeCount, isLiked: isLiked, action: toggleLike)
            Spacer()
            actionButton(systemName: "square.and.arrow.up", count: 0) {
                showShareSheet = true
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.secondary)
    }

    private func actionButton(systemName: String, count: Int, isLiked: Bool = false, action: @escaping () -> Void, toggledColor: Color = .red) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: getIconName(systemName: systemName, isLiked: isLiked))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isLiked ? toggledColor : .secondary)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isLiked ? toggledColor : .secondary)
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
        .onHover { isHovered in
            // Optional: Add hover effect for macOS
        }
    }
    
    private func getIconName(systemName: String, isLiked: Bool) -> String {
        switch systemName {
        case "heart":
            return isLiked ? "heart.fill" : "heart"
                    case "arrow.triangle.2.circlepath":
                            return "arrow.triangle.2.circlepath"
        default:
            return systemName + (isLiked ? ".fill" : "")
        }
    }

    private var repliesHeader: some View {
        Text("Most relevant replies")
            .appTextStyle(.secondary)
            .foregroundColor(.primary)
            .padding(.vertical, 8)
    }

    // MARK: - Replies Section
    private var repliesSection: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if isDiscovery {
                ForEach(discoveryComments) { comment in
                    TwitterCommentRow(
                        parent: .discovery(id: favorite.id.uuidString),
                        comment: comment,
                        onReply: {
                            commentToReplyInSheet = IdentifiableComment(comment)
                        },
                        onDelete: {
                            // Immediately remove comment from UI for instant feedback
                            if let index = discoveryComments.firstIndex(where: { $0.id == comment.id }) {
                                discoveryComments.remove(at: index)
                                commentCount = max(0, commentCount - 1)
                                // Update social state manager
                                socialStateManager.updateDiscoveryCommentCount(for: favorite.id.uuidString, commentCount: commentCount)
                            }
                            // Force refresh from server to ensure consistency
                            Task {
                                await forceRefreshComments()
                            }
                        }
                    )
                    .padding(.vertical, 8)
                    Divider()
                }
            } else {
                ForEach(comments) { comment in
                    TwitterCommentRow(
                        parent: .review(id: favorite.id.uuidString),
                        comment: comment,
                        onReply: {
                            commentToReplyInSheet = IdentifiableComment(comment)
                        },
                        onDelete: {
                            // Immediately remove comment from UI for instant feedback
                            if let index = comments.firstIndex(where: { $0.id == comment.id }) {
                                comments.remove(at: index)
                                commentCount = max(0, commentCount - 1)
                                // Update social state manager
                                socialStateManager.updateReviewCommentCount(for: favorite.id.uuidString, commentCount: commentCount)
                            }
                            // Force refresh from server to ensure consistency
                            Task {
                                await forceRefreshComments()
                            }
                        },
                        isHighlighted: targetCommentId == comment.id,
                        mentionedUsers: comment.mentionedUsers ?? []
                    )
                    .id(comment.id)
                    .padding(.vertical, 8)
                    Divider()
                }
            }
        }
    }

    // MARK: - Reply Composer
    private var replyComposerView: some View {
        VStack(spacing: 0) {
            Divider()
            
            // Reply target indicator
            if let replyTarget = replyTarget {
                HStack {
                    Text("Replying to @\(replyTarget.author?.username ?? replyTarget.author?.displayName ?? "user")")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Cancel") {
                        self.replyTarget = nil
                        self.newComment = ""
                    }
                    .font(.caption)
                    .foregroundColor(.blue)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 12)
            }
            
            HStack(spacing: 12) {
                

                ProfileAvatar.smallTappable(
                    avatarUrl: authViewModel.profile?.avatar_url ?? authViewModel.user?.avatar_url,
                    authorId: AuthService.shared.session?.user.id
                )
                .onAppear {
                    let avatar = authViewModel.profile?.avatar_url ?? authViewModel.user?.avatar_url
                    // ReviewDetailView: composer avatarUrl
                }
                
                MentionTextField(
                    text: $newComment,
                    placeholder: replyTarget == nil ? "Add a comment..." : "Post your reply...",
                    axis: .vertical,
                    externalFocus: $isInputFocused
                )
                .focused($isInputFocused)
                
                if !newComment.isEmpty {
                    Button(action: {
                        Task { await postComment() }
                    }) {
                        Text("Post")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.blue)
                            .clipShape(Capsule())
                    }
                    .transition(.opacity.combined(with: .scale))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.systemBackground))
        }
    }

    @ViewBuilder
    private var postContentView: some View {
        headerRow
        
        if let review = favorite.review, !review.isEmpty {
            Text(review)
                .font(.body)
                .foregroundColor(.primary)
        }

        ratingRow

        artworkView
        
        Text(favorite.createdAt.formatted(date: .abbreviated, time: .shortened))
            .font(.footnote)
            .foregroundColor(.secondary)

    }

    @ViewBuilder
    private var artworkView: some View {
        if favorite.itemType == "song", let song = favorite.toSong() {
            NavigationLink(destination: NewSongDetailView(song: song)) {
                ArtworkView(item: .song(song))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipped()
                    .cornerRadius(8)
                    .overlay(
                        GeometryReader { geo in
                            Color.clear

                        }
                    )
            }
            .buttonStyle(PlainButtonStyle())
        } else if favorite.itemType == "album", let album = favorite.toAlbum() {
            NavigationLink(destination: AlbumDetailView(album: album)) {
                ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl))
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipped()
                .cornerRadius(8)
            }
            .buttonStyle(PlainButtonStyle())
        } else if favorite.itemType == "artist" {
            let artistName = favorite.artist ?? favorite.title ?? favorite.itemId
            NavigationLink(destination: ArtistDetailView(artistName: artistName)) {
                ArtworkView(item: .artist(name: artistName, url: nil))
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipped()
                    .cornerRadius(8)
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    private var socialBar: some View {
        HStack(spacing: 24) {
            likeButton
            commentButton
            actionButton(systemName: "square.and.arrow.up", count: 0) {
                showShareSheet = true
            }
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundColor(.primary)
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Group {
                if let profile = profile, let userID = UUID(uuidString: profile.id) {
                    Button(action: {
                        selectedProfileForNavigation = userID
                    }) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 40)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else if let url = profile?.avatar_url {
                    ProfileAvatar(avatarUrl: url, size: 40)
                }
            }
            VStack(alignment: .leading) {
                Text(profile?.displayName ?? profile?.username ?? "Unknown")
                    .font(.headline)
                if let username = profile?.username {
                    Text("@\(username)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
    }

    // Moved rating stars display here for immediate context
    @ViewBuilder private var ratingRow: some View {
        if isDiscovery {
            Text("DISCOVERY")
                .font(.caption2.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(colors: [Color.purple, Color.indigo], startPoint: .top, endPoint: .bottom)
                )
                .clipShape(Capsule())
                .padding(.vertical, 4)
        } else if let rating = favorite.rating, rating > 0 {
            HStack(spacing: 2) {
                ForEach(0..<5) { idx in
                    let filled = rating >= Double(idx)+1
                    let half = !filled && rating >= Double(idx)+0.5
                    Image(systemName: filled ? "star.fill" : (half ? "star.leadinghalf.filled" : "star"))
                        .foregroundColor(filled || half ? .yellow : .secondary)
                        .appTextStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Social Buttons
    private var likeButton: some View {
        Button(action: toggleLike) {
            HStack(spacing: 4) {
                if isLoadingLike {
                    ProgressView().scaleEffect(0.6)
                } else {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .foregroundColor(isLiked ? .red : .primary)
                }
                if likeCount > 0 {
                    Text("\(likeCount)").font(.subheadline)
                }
            }
        }
    }

    private var commentButton: some View {
        Button(action: { isInputFocused = true }) {
            HStack(spacing: 4) {
                Image(systemName: "message")
                if commentCount > 0 {
                    Text("\(commentCount)").font(.subheadline)
                }
            }
        }
    }

    // MARK: - Social helpers
    private func loadSocialData() {
        Task { 
            await loadLikeStatus()
            await loadLikeCount() 
            await loadCommentCount()
            await loadRepostStatus()
            await loadRepostCount()
        }
    }

    private func loadComments() async {
        do {
            if isDiscovery {
                // Use cache first for discovery comments too
                let discoveryId = favorite.id.uuidString
                let rawComments: [DiscoveryComment]
                if let cached = discoveryCommentService.cachedComments(for: discoveryId) {
                    rawComments = cached
                } else {
                    rawComments = try await discoveryCommentService.fetchComments(for: discoveryId)
                }
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { discoveryComments = roots }
            } else {
                // Tip #1 - use cache first
                let reviewId = favorite.id.uuidString
                let rawComments: [ReviewComment]
                if let cached = reviewCommentService.cachedComments(for: reviewId) {
                    rawComments = cached
                } else {
                    rawComments = try await reviewCommentService.fetchComments(for: reviewId)
                }
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { comments = roots }
            }
        } catch {
        }
    }
    
    /// Force refresh comments by clearing cache and fetching fresh data
    private func forceRefreshComments() async {
        // ReviewDetailView: forceRefreshComments
        do {
            if isDiscovery {
                let discoveryId = favorite.id.uuidString
                discoveryCommentService.clearCache(for: discoveryId)
                let rawComments = try await discoveryCommentService.fetchComments(for: discoveryId)
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { discoveryComments = roots }
                // ReviewDetailView: fetched discovery comments
            } else {
                let reviewId = favorite.id.uuidString
                reviewCommentService.clearCache(for: reviewId)
                let rawComments = try await reviewCommentService.fetchComments(for: reviewId)
                let roots = rawComments.filter { $0.parentId == nil }
                await MainActor.run { comments = roots }
                // ReviewDetailView: fetched review comments
            }
        } catch {
            // ReviewDetailView: forceRefreshComments failed
        }
    }
    private func loadLikeStatus() async {
        do {
            let liked = try await (isDiscovery ? DiscoveryService.shared.hasLikedDiscovery(favorite.id.uuidString) : supabaseService.hasLikedReview(favorite.id.uuidString))
            await MainActor.run { isLiked = liked }
        } catch {
        }
    }
    private func loadLikeCount() async {
        do {
            let count = try await (isDiscovery ? DiscoveryService.shared.getLikeCount(for: favorite.id.uuidString) : supabaseService.getLikeCount(for: favorite.id.uuidString))
            await MainActor.run { likeCount = count }
        } catch {
        }
    }
    private func loadCommentCount() async {
        do {
            if isDiscovery {
                let count = try await discoveryCommentService.getCommentCount(for: favorite.id.uuidString)
                await MainActor.run { 
                    commentCount = count
                    // Update social state manager
                    socialStateManager.updateDiscoveryCommentCount(for: favorite.id.uuidString, commentCount: count)
                }
            } else {
                let count = try await reviewCommentService.getCommentCount(for: favorite.id.uuidString)
                await MainActor.run { 
                    commentCount = count
                    // Update social state manager
                    socialStateManager.updateReviewCommentCount(for: favorite.id.uuidString, commentCount: count)
                }
            }
        } catch {
        }
    }
    
    private func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .review, contentId: favorite.id)
            await MainActor.run { isReposted = reposted }
        } catch {
        }
    }
    
    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .review, contentId: favorite.id)
            await MainActor.run { repostCount = count }
        } catch {
        }
    }
    
    private func toggleRepost() {
        guard !isLoadingRepost else { return }
        isLoadingRepost = true
        
        let wasReposted = isReposted
        
        // Optimistic UI update
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        
        Task {
            do {
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .review, contentId: favorite.id)
                } else {
                    try await RepostService.shared.createRepost(contentType: .review, contentId: favorite.id)
                }
                
                // Refresh data after operation
                await loadRepostStatus()
                await loadRepostCount()
                
                await MainActor.run { isLoadingRepost = false }
                
                // Update social state manager
                await MainActor.run {
                    if isDiscovery {
                        socialStateManager.updateDiscoveryRepostState(
                            for: favorite.id.uuidString,
                            isReposted: isReposted,
                            repostCount: repostCount
                        )
                    } else {
                        socialStateManager.updateReviewRepostState(
                            for: favorite.id.uuidString,
                            isReposted: isReposted,
                            repostCount: repostCount
                        )
                    }
                }
            } catch {
                // Revert on error
                await MainActor.run {
                    isReposted = wasReposted
                    repostCount += wasReposted ? 1 : -1
                    isLoadingRepost = false
                }
            }
        }
    }

    private func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true
        let wasLiked = isLiked

        // Optimistic UI update
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1

        Task {
            do {
                if wasLiked {
                    if isDiscovery {
                        try await DiscoveryService.shared.unlikeDiscovery(favorite.id.uuidString)
                    } else {
                        try await supabaseService.unlikeReview(favorite.id.uuidString)
                    }
                } else {
                    if isDiscovery {
                        try await DiscoveryService.shared.likeDiscovery(favorite.id.uuidString)
                    } else {
                        try await supabaseService.likeReview(favorite.id.uuidString)
                    }
                }
                await loadLikeStatus()
                await loadLikeCount()
                await MainActor.run { isLoadingLike = false }
                
                // Update social state manager
                await MainActor.run {
                    if isDiscovery {
                        socialStateManager.updateDiscoveryLikeState(
                            for: favorite.id.uuidString,
                            isLiked: isLiked,
                            likeCount: likeCount
                        )
                    } else {
                        socialStateManager.updateReviewLikeState(
                            for: favorite.id.uuidString,
                            isLiked: isLiked,
                            likeCount: likeCount
                        )
                    }
                }
            } catch {
                // Revert on error
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount += wasLiked ? 1 : -1
                    isLoadingLike = false
                }
            }
        }
    }

    // MARK: - Action Helpers
    private var isCurrentUserPost: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { return false }
        let reviewUserIdLower = favorite.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        return reviewUserIdLower == currentIdLower
    }
    
    // MARK: - Animated Deletion
    private func animatedDelete() {
        guard !isDeleting else { return } // Prevent multiple triggers
        
        // Phase 1: Bubble expand with flash (0.15s)
        withAnimation(.easeOut(duration: 0.15)) {
            deleteScale = 1.1
            deleteRotation = 5.0
            deleteOpacity = 1.2 // Brief bright flash
        }
        
        // Phase 2: Quick opacity correction (0.05s delay)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeOut(duration: 0.05)) {
                deleteOpacity = 0.95
            }
        }
        
        // Phase 3: Burst collapse (0.2s delay)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                isDeleting = true
                deleteScale = 0.0
                deleteRotation = 25.0
                deleteOpacity = 0.0
            }
        }
        
        // Phase 4: Trigger actual deletion
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            deletePost()
        }
    }
    
    private func deletePost() {
        Task {
            do {
                if isDiscovery {
                    // Handle discovery deletion
                    try await DiscoveryService.shared.deleteDiscovery(discoveryId: favorite.id)
                    NotificationCenter.default.post(name: .discoveryDeleted, object: favorite.id.uuidString)
                } else {
                    // Handle review deletion
                    switch favorite.itemType {
                    case "song":
                        if let song = favorite.toSong() {
                            try await reviewService.deleteReview(for: song)
                        }
                    case "album":
                        if let album = favorite.toAlbum() {
                            try await reviewService.deleteReview(for: album)
                        }
                    case "artist":
                        if let artistName = favorite.title {
                            try await reviewService.deleteReview(for: artistName)
                        }
                    default:
                        // Fallback to ID-based delete (if supported by backend)
                        try await reviewService.deleteReview(for: favorite.id)
                    }
                    NotificationCenter.default.post(name: .reviewDeleted, object: favorite.id.uuidString)
                }
                
                await MainActor.run { 
                    showSuccessAlert = true
                    // Dismiss after a short delay to allow user to see the success message
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        dismiss()
                    }
                }
            } catch {
                // Handle error - could add error alert here in the future
            }
        }
    }
    
    private func reportPost() {
        showReportSheet = true
    }
    
    // MARK: - Composer
    private func postComment() async {
        let content = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        let parentId = replyTarget?.id
        // ReviewDetailView: postComment

        // Build optimistic placeholder comment
        let tempId = UUID()
        let currentUserId = AuthService.shared.session?.user.id ?? UUID()
        if isDiscovery {
            let placeholder = DiscoveryComment(
                id: tempId,
                discoveryId: favorite.id.uuidString,
                authorId: currentUserId,
                content: content,
                createdAt: Date(),
                parentId: parentId,
                author: authViewModel.profile ?? authViewModel.user,
                mentionedUsers: nil
            )
            await MainActor.run {
                withAnimation(.easeOut) {
                    discoveryComments.append(placeholder)
                }
                if parentId == nil { commentCount += 1 }
            }
        } else {
            let placeholder = ReviewComment(
                id: tempId,
                reviewId: favorite.id.uuidString,
                authorId: currentUserId,
                content: content,
                createdAt: Date(),
                parentId: parentId,
                author: authViewModel.profile ?? authViewModel.user,
                mentionedUsers: nil
            )
            await MainActor.run {
                withAnimation(.easeOut) {
                    comments.append(placeholder)
                }
                if parentId == nil { commentCount += 1 }
            }
        }
        // Scroll to the new optimistic comment
        NotificationCenter.default.post(name: NSNotification.Name("ScrollToComment"), object: tempId)

        // Clear input and dismiss keyboard
        await MainActor.run {
            newComment = ""
            isInputFocused = false
            replyTarget = nil
        }
        Task {
            do {
                if isDiscovery {
                    // ReviewDetailView: posting discovery comment
                    let newCommentObj = try await discoveryCommentService.addComment(discoveryId: favorite.id.uuidString, content: content, parentId: parentId)
                    // ReviewDetailView: discovery comment posted successfully
                    await MainActor.run {
                        if let idx = discoveryComments.firstIndex(where: { $0.id == tempId }) {
                            discoveryComments[idx] = newCommentObj
                        }
                    }
                } else {
                    // ReviewDetailView: posting review comment
                    let newCommentObj = try await reviewCommentService.addComment(reviewId: favorite.id.uuidString, content: content, parentId: parentId)
                    // ReviewDetailView: review comment posted successfully
                    await MainActor.run {
                        if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                            comments[idx] = newCommentObj
                        }
                    }
                }
                
                // Add a small delay to ensure mentions are processed in the database
                try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                
                // ReviewDetailView: refreshing comments after post
                // Force refresh to get the complete data including mentions
                await forceRefreshComments()
                await loadCommentCount()
                // ReviewDetailView: refresh complete

            } catch {
                // ReviewDetailView: failed to post comment
                await MainActor.run {
                    if isDiscovery {
                        if let idx = discoveryComments.firstIndex(where: { $0.id == tempId }) {
                            discoveryComments.remove(at: idx)
                        }
                    } else {
                        if let idx = comments.firstIndex(where: { $0.id == tempId }) {
                            comments.remove(at: idx)
                        }
                    }
                    if parentId == nil {
                        commentCount = max(0, commentCount - 1)
                    }
                }
            }
        }
    }

    // Add stub for editing posts
    private func editPost() {
                        // Implement edit post functionality
    }
} 

// MARK: - FlexibleChipWrap (helper to wrap chips)
fileprivate struct FlexibleChipWrap<Item: Identifiable, Content: View>: View {
    let items: [Item]
    let content: (Item) -> Content
    @State private var totalHeight: CGFloat = .zero

    var body: some View {
        GeometryReader { geo in
            self.generateContent(in: geo)
        }
        .frame(height: totalHeight)
    }

    private func generateContent(in geo: GeometryProxy) -> some View {
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        return ZStack(alignment: .topLeading) {
            ForEach(items) { item in
                content(item)
                    .alignmentGuide(.leading) { d in
                        if (currentX + d.width) > geo.size.width {
                            currentX = 0
                            currentY += d.height + 6
                        }
                        let result = currentX
                        currentX += d.width + 6
                        return result
                    }
                    .alignmentGuide(.top) { _ in
                        let result = currentY
                        return result
                    }
            }
        }
        .background(HeightReader(height: $totalHeight))
    }
}

fileprivate struct HeightReader: View {
    @Binding var height: CGFloat
    var body: some View {
        GeometryReader { geo in
            Color.clear
                .preference(key: HeightPreferenceKey.self, value: geo.size.height)
        }
        .onPreferenceChange(HeightPreferenceKey.self) { value in
            if self.height != value { self.height = value }
        }
    }
}

fileprivate struct HeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

