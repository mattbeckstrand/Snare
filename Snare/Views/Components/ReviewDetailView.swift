import SwiftUI
import Kingfisher

/// Twitter-style detailed view of a single review.
struct ReviewDetailView: View {
    @State var favorite: UserFavorite
    let profile: Profile?
    var autoFocus: Bool = false
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State var selectedProfileForNavigation: UUID? = nil

    // Social state
    @State var isLiked = false
    @State var likeCount = 0
    @State var commentCount = 0
    @State var isReposted = false
    @State var repostCount = 0
    @State var isLoadingRepost = false
    @State private var showComments = false
    @State var showShareSheet = false
    @State var showActionSheet = false
    @State var targetCommentId: UUID? = nil
    @State var showReportSheet = false
    @State private var showLikersSheet = false
    @State private var isEditing = false
    // Simplified: rely on centralized ArtworkView for artist images
    @State private var showDeleteConfirmation = false
    @State var showSuccessAlert = false
    
    // Animation state for deletion
    @State var isDeleting = false
    @State var deleteScale: CGFloat = 1.0
    @State var deleteRotation: Double = 0.0
    @State var deleteOpacity: Double = 1.0

    // Inline comments & composer
    // Comments arrays for reviews and discoveries
    @State var comments: [ReviewComment] = []
    @State var discoveryComments: [DiscoveryComment] = []
    @State var newComment: String = ""
    @State var replyTarget: ReviewComment? = nil
    @State var commentToReplyInSheet: IdentifiableComment?
    @State private var navigateToThread: IdentifiableComment?
    @FocusState var isInputFocused: Bool
    @State var isLoadingLike = false
    @State var attachedSongs: [Song] = []
    @State var isOpeningSongId: UUID? = nil
    @State var showOriginalOverlay = false



    @StateObject var supabaseService = SupabaseService.shared
    @StateObject var reviewCommentService = ReviewCommentService.shared
    @StateObject var discoveryCommentService = DiscoveryCommentService.shared
    @StateObject var reviewService = UnifiedReviewService.shared
    @StateObject var socialStateManager = SocialStateManager.shared

    let isDiscovery: Bool
    var customReviewTitle: String? {
        guard let meta = favorite.itemMetadata, let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let t = json["reviewTitle"] as? String, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return t
    }

    var editedAtDate: Date? {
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

    var previousReviewText: String? {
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
                FrostedIconButton(systemName: "chevron.left", action: {
                    dismiss()
                })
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
                ReportSheet(
                    contentType: .discovery(id: favorite.id),
                    onDismiss: {
                        showReportSheet = false
                    }
                )
            } else {
                ReportSheet(
                    contentType: .review(id: favorite.id),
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
                            let attr = AttributedString(markdownPreservingWhitespace: original)
                            Text(attr)
                                .foregroundColor(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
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
                .transition(.snareFade)
            }
        }
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
        }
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
