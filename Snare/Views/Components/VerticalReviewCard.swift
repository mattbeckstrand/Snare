import SwiftUI

// MARK: - Vertical Review Card
struct VerticalReviewCard: View {
    let review: UserFavorite
    let profile: Profile?
    let isCurrentUser: Bool
    let onCardTapped: () -> Void
    let onReviewUpdated: (() -> Void)?
    let onAlbumArtTapped: ((UserFavorite) -> Void)?
    let enableShowMore: Bool
    
    @State private var imageLoaded = false
    @State private var isEditing = false
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLoadingLike = false
    @State private var showComments = false
    @State private var showShareSheet = false
    @State private var showFullReview = false
    @State private var isReviewTruncated = false
    @State private var showMoreOptions = false
    @State private var showReportSheet = false

    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var reviewService = UnifiedReviewService.shared

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                albumArtworkView(isBackground: true)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .blur(radius: 30, opaque: true)
                    .scaleEffect(1.2)
                    .clipped()

                Color.black.opacity(0.35)

                VStack(spacing: 0) {
                    headerSection.padding(.horizontal).padding(.top, geometry.safeAreaInsets.top + 60)
                    Spacer()
                    VStack(spacing: 16) {
                        albumArtworkView()
                            .frame(width: geometry.size.width * 0.7, height: geometry.size.width * 0.7)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(color: .black.opacity(0.3), radius: 15, x: 0, y: 10)
                            .onTapGesture { onAlbumArtTapped?(review) }
                        
                        titleArtistSection
                        
                        if let rating = review.rating, rating > 0 { displayRatingStars(rating: rating) }
                        
                        ReviewTextWithShowMore(text: review.review ?? "", isTruncated: $isReviewTruncated, showFullReview: $showFullReview, availableHeight: 100, enableShowMore: enableShowMore)
                            .padding(.leading, 32).padding(.trailing, 60)
                    }
                    Spacer()
                }
                .foregroundColor(.white).padding(.bottom, 100)

                socialOverlay
                
                // Discovery indicator in top right
                if isDiscoveryShare {
                    discoveryIndicator
                        .padding(.top, geometry.safeAreaInsets.top + 20)
                        .padding(.trailing, 20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(Color.black)
            .clipped()
            .confirmationDialog("More Options", isPresented: $showMoreOptions, titleVisibility: .visible) { moreOptions }
            .sheet(isPresented: $showReportSheet) { ReportReviewSheet(review: review, onDismiss: { showReportSheet = false }) }
            .onTapGesture(perform: onCardTapped)
            .onAppear(perform: loadSocialData)
            .sheet(isPresented: $showFullReview) { fullReviewSheet }
            .sheet(isPresented: $isEditing) { editSheet }
            .sheet(isPresented: $showComments) { commentsSheet }
            .sheet(isPresented: $showShareSheet) { shareSheet }
        }
    }

    // MARK: - Subviews
    private var headerSection: some View {
        HStack(spacing: 12) {
            ProfileAvatar(avatarUrl: profile?.avatar_url, size: 40, borderWidth: 1, borderColor: .white.opacity(0.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(reviewLabel).font(.system(size: 16, weight: .bold))
                Text(formatDate(review.createdAt)).font(.system(size: 13, weight: .medium)).opacity(0.8)
            }.shadow(color: .black.opacity(0.3), radius: 2)
            Spacer()
            itemTypeIndicator
        }
    }

    private var itemTypeIndicator: some View {
        HStack(spacing: 8) {
            Image(systemName: getItemTypeIcon()).font(.system(size: 14, weight: .semibold))
            Text(getItemTypeText().uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.5)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(LinearGradient(gradient: Gradient(colors: [getItemTypeColor(), getItemTypeColor().opacity(0.8)]), startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(Capsule()).shadow(color: getItemTypeColor().opacity(0.3), radius: 4, x: 0, y: 2)
    }

    @ViewBuilder private func albumArtworkView(isBackground: Bool = false) -> some View {
        ZStack {
            if !isBackground {
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.gray.opacity(0.1), Color.gray.opacity(0.05)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing)
                    )
            }
            if review.itemType == "song", let song = review.toSong() {
                MusicArtworkView(song: song)
            } else {
                let artUrl: String? = {
                    if let metadata = review.itemMetadata,
                       let data = metadata.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        switch review.itemType {
                        case "album":
                            if let albumArtUrl = json["albumArtUrl"] as? String, !albumArtUrl.isEmpty { return albumArtUrl }
                            return json["artworkUrl"] as? String
                        case "artist":
                            return json["artistArtUrl"] as? String
                        case "song":
                            return json["albumArtUrl"] as? String
                        default: return nil
                        }
                    }
                    return nil
                }()
                if let url = artUrl, !url.isEmpty {
                    if review.itemType == "artist" {
                        ArtistArtworkView(artistName: review.title ?? review.artist ?? "Unknown Artist", artworkUrl: url)
                            .onAppear { imageLoaded = true }
                    } else {
                        CachedAsyncImage(urlString: url) { img in
                            img.resizable().aspectRatio(contentMode: .fill).onAppear { imageLoaded = true }
                        } placeholder: { 
                            if isBackground {
                                Rectangle().fill(Color.gray)
                            } else {
                                placeholderView
                            }
                        }
                    }
                } else {
                    if review.itemType == "artist" {
                        ArtistArtworkView(artistName: review.title ?? review.artist ?? "Unknown Artist")
                            .onAppear { imageLoaded = true }
                    } else {
                        if isBackground {
                            Rectangle().fill(Color.gray)
                        } else {
                            placeholderView
                        }
                    }
                }
            }
        }
    }

    private var placeholderView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.2))
            VStack(spacing: 12) {
                Image(systemName: getPlaceholderIcon())
                    .font(.system(size: 40, weight: .light))
                    .foregroundColor(.white.opacity(0.6))
                Text(getPlaceholderText())
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
            }
        }
    }

    private var titleArtistSection: some View {
        VStack(spacing: 4) {
            Text(review.title ?? "Unknown")
                .font(.system(size: 24, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if let artist = review.artist, !artist.isEmpty {
                Text(artist)
                    .font(.system(size: 17, weight: .medium))
                    .opacity(0.8)
                    .multilineTextAlignment(.center)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 3, x: 0, y: 2)
        .padding(.horizontal, 24)
    }

    private func displayRatingStars(rating: Double) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<5, id: \.self) { index in
                let lower = Double(index)
                let symbol: String = {
                    if rating >= lower + 1 { return "star.fill" }
                    else if rating >= lower + 0.5 { return "star.leadinghalf.filled" }
                    else { return "star" }
                }()
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(symbol == "star" ? Color.white.opacity(0.3) : .yellow)
                    .shadow(color: symbol == "star" ? .clear : .yellow.opacity(0.5), radius: 3, x: 0, y: 1)
            }
        }
    }

    // MARK: - Social Overlay
    private var socialOverlay: some View {
        VStack(spacing: 18) {
            likeButton; commentButton; shareButton; moreOptionsButton
        }
        .padding(.trailing, 20).padding(.bottom, 90)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    private var likeButton: some View {
        VStack(spacing: 6) {
            Button(action: toggleLike) {
                if isLoadingLike {
                    ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white)).scaleEffect(0.7)
                } else {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 22, weight: .medium)).foregroundColor(isLiked ? .red : .white)
                        .scaleEffect(isLiked ? 1.2 : 1.0).animation(.spring(response: 0.3, dampingFraction: 0.6), value: isLiked)
                }
            }
            Text(likeCount > 0 ? "\(likeCount)" : " ").font(.system(size: 12, weight: .semibold))
        }
    }

    private var commentButton: some View {
        VStack(spacing: 6) {
            Button(action: { showComments = true }) { Image(systemName: "message").font(.system(size: 22, weight: .medium)) }
            Text(commentCount > 0 ? "\(commentCount)" : " ").font(.system(size: 12, weight: .semibold))
        }
    }
    
    private var shareButton: some View { Button(action: { showShareSheet = true }) { Image(systemName: "paperplane").font(.system(size: 22, weight: .medium)) } }
    private var moreOptionsButton: some View { Button(action: { showMoreOptions = true }) { Image(systemName: "ellipsis").font(.system(size: 22, weight: .medium)) } }

    @ViewBuilder private var moreOptions: some View {
        if isCurrentUser {
            Button("Edit Review") { isEditing = true }
            Button("Delete Review", role: .destructive, action: deleteReview)
        } else {
            Button("Report Review", role: .destructive) { showReportSheet = true }
        }
    }

    // MARK: - Sheets
    private var editSheet: some View { ReviewEditSheet(review: review, onDismiss: { isEditing = false }, onSave: { _, _ in isEditing = false; onReviewUpdated?() }) }
    private var commentsSheet: some View { ReviewCommentsSheet(review: review, commentCount: $commentCount, onDismiss: { showComments = false }) }
    private var shareSheet: some View { ReviewShareSheet(review: review, onDismiss: { showShareSheet = false }) }
    private var fullReviewSheet: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(review.title ?? "Unknown").font(.largeTitle).bold()
                        if let artist = review.artist, !artist.isEmpty {
                            Text(artist).font(.title3).foregroundColor(.secondary)
                        }
                    }.padding([.horizontal, .top])
                    if let rating = review.rating, rating > 0 {
                        displayRatingStars(rating: rating).padding(.horizontal)
                    }
                    Divider().padding(.horizontal)
                    Text(review.review ?? "").padding(.horizontal)
                }
            }
            .navigationTitle("Full Review").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showFullReview = false } }
        }
    }

    // MARK: - Helpers
    private var reviewLabel: String { isCurrentUser ? "Your Review" : "\(profile?.displayName ?? "User")'s Review" }
    private func formatDate(_ date: Date) -> String { let f = DateFormatter(); f.dateStyle = .medium; return f.string(from: date) }
    private func getPlaceholderIcon() -> String { switch review.itemType { case "song": return "music.note"; case "album": return "opticaldisc"; case "artist": return "person.2.fill"; default: return "music.note" } }
    private func getPlaceholderText() -> String { switch review.itemType { case "song": return "Song"; case "album": return "Album"; case "artist": return "Artist"; default: return "Music" } }
    private func getItemTypeIcon() -> String { getPlaceholderIcon() }
    private func getItemTypeText() -> String { getPlaceholderText() }
    private func getItemTypeColor() -> Color { switch review.itemType { case "song": return .blue; case "album": return .purple; case "artist": return .orange; default: return .gray } }
    
    // MARK: - Data Methods
    private func loadSocialData() { Task { await loadLikeStatus(); await loadLikeCount(); await loadCommentCount() } }
    private func loadLikeStatus() async { do { let liked = try await supabaseService.hasLikedReview(review.id); await MainActor.run { isLiked = liked } } catch { print("Error loading like status: \(error)") } }
    private func loadLikeCount() async { do { let count = try await supabaseService.getLikeCount(for: review.id); await MainActor.run { likeCount = count } } catch { print("Error loading like count: \(error)") } }
    private func loadCommentCount() async { do { let count = try await reviewCommentService.getCommentCount(for: review.id); await MainActor.run { commentCount = count } } catch { print("Error loading comment count: \(error)") } }

    private func toggleLike() {
        guard !isLoadingLike else { return }
        isLoadingLike = true
        let wasLiked = isLiked
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
        
        Task {
            do {
                if wasLiked { try await supabaseService.unlikeReview(review.id) }
                else { try await supabaseService.likeReview(review.id) }
                await loadLikeCount()
                await MainActor.run { isLoadingLike = false }
            } catch {
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount += wasLiked ? 1 : -1
                    isLoadingLike = false
                }
            }
        }
    }

    private func deleteReview() {
        Task {
            do {
                switch review.itemType {
                case "song": if let item = review.toSong() { try await reviewService.deleteReview(for: item) }
                case "album": if let item = review.toAlbum() { try await reviewService.deleteReview(for: item) }
                case "artist": if let title = review.title { try await reviewService.deleteReview(for: title) }
                default: break
                }
                await MainActor.run { onReviewUpdated?() }
            } catch { print("Error deleting review: \(error)") }
        }
    }

    // MARK: - Discovery Indicator
    private var discoveryIndicator: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
            Text("Discovery")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .tracking(0.5)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [Color.blue, Color.blue.opacity(0.8)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(Capsule())
        .shadow(color: Color.blue.opacity(0.4), radius: 4, x: 0, y: 2)
    }

    // MARK: - Computed Properties
    private var isDiscoveryShare: Bool {
        if let metadata = review.itemMetadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let shareType = json["share_type"] as? String {
            return shareType == "discovery"
        }
        return false
    }
} 
