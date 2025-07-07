import SwiftUI

// MARK: - Review Card Configuration

enum ReviewCardStyle {
    case feed
    case profile
    case compact
    case detail
    case reel
    case activity
}

enum ReviewCardInteractionMode {
    case readOnly
    case viewOnly
    case editable
    case interactive
}

enum ReviewCardContentType {
    case song(Song, UserFavorite)
    case album(Album, UserFavorite)
    case artist(String, UserFavorite)
    case userFavorite(UserFavorite, Profile)
}

// MARK: - Main Review Card Component

struct ReviewCard: View {
    let contentType: ReviewCardContentType
    let style: ReviewCardStyle
    let interactionMode: ReviewCardInteractionMode
    
    // Optional configurations
    let showUser: Bool
    let showTimestamp: Bool
    let showComments: Bool
    let showActions: Bool
    let maxReviewLines: Int?
    let onUserTapped: (() -> Void)?
    let onCardTapped: (() -> Void)?
    let onCommentTapped: (() -> Void)?
    let onEditTapped: (() -> Void)?
    let onDeleteTapped: (() -> Void)?
    
    // Internal state
    @StateObject private var reviewManager = ReviewManager.shared
    @StateObject private var profileViewModel = ProfileViewModel.shared
    @State private var showFullReview = false
    @State private var artistArtworkUrl: String = ""
    @State private var comments: [ReviewComment] = []
    @State private var isLoadingComments = false
    @State private var isFavorited = false
    @State private var showEditModal = false
    @State private var showDeleteAlert = false
    
    // MARK: - Initializers
    
    init(
        contentType: ReviewCardContentType,
        style: ReviewCardStyle = .feed,
        interactionMode: ReviewCardInteractionMode = .interactive,
        showUser: Bool = true,
        showTimestamp: Bool = true,
        showComments: Bool = true,
        showActions: Bool = true,
        maxReviewLines: Int? = nil,
        onUserTapped: (() -> Void)? = nil,
        onCardTapped: (() -> Void)? = nil,
        onCommentTapped: (() -> Void)? = nil,
        onEditTapped: (() -> Void)? = nil,
        onDeleteTapped: (() -> Void)? = nil
    ) {
        self.contentType = contentType
        self.style = style
        self.interactionMode = interactionMode
        self.showUser = showUser
        self.showTimestamp = showTimestamp
        self.showComments = showComments
        self.showActions = showActions
        self.maxReviewLines = maxReviewLines
        self.onUserTapped = onUserTapped
        self.onCardTapped = onCardTapped
        self.onCommentTapped = onCommentTapped
        self.onEditTapped = onEditTapped
        self.onDeleteTapped = onDeleteTapped
    }
    
    // MARK: - Body
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header (user info)
            if showUser {
                headerView
            }
            
            // Main content
            contentView
            
            // Review text
            if let reviewText = review.review, !reviewText.isEmpty {
                reviewTextView(reviewText)
            }
            
            // Actions
            if showActions && interactionMode != .readOnly {
                actionsView
            }
        }
        .background(backgroundView)
        .contentShape(Rectangle())
        .onTapGesture {
            if interactionMode == .interactive {
                onCardTapped?()
            }
        }
        .onAppear {
            loadAdditionalData()
        }
        .sheet(isPresented: $showEditModal) {
            ReviewModal(
                contentType: reviewContentType,
                mode: .edit,
                style: .full,
                isPresented: $showEditModal,
                initialReview: review.review ?? "",
                initialRating: review.rating ?? 0,
                onSuccess: {
                    // Refresh data after edit
                    Task {
                        await profileViewModel.fetchFavorites()
                    }
                }
            )
        }
        .alert("Delete Review", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                deleteReview()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete this review? This action cannot be undone.")
        }
    }
    
    // MARK: - Header View
    
    @ViewBuilder
    private var headerView: some View {
        HStack(spacing: 12) {
            if let user = profile {
                Button(action: {
                    onUserTapped?()
                }) {
                    HStack(spacing: 12) {
                        ProfileAvatar.medium(avatarUrl: user.avatar_url)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(user.display_name ?? user.username ?? "Unknown")
                                .font(.system(size: headerFontSize, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            if showTimestamp {
                                Text(review.createdAt, style: .time)
                                    .font(.system(size: timestampFontSize, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(onUserTapped == nil)
            }
            
            Spacer()
            
            // Review indicator pill
            reviewPill
            
            // Edit menu for current user's reviews
            if interactionMode == .editable {
                Menu {
                    Button("Edit Review") {
                        showEditModal = true
                    }
                    Button("Delete Review", role: .destructive) {
                        showDeleteAlert = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(headerPadding)
    }
    
    // MARK: - Content View
    
    @ViewBuilder
    private var contentView: some View {
        HStack(alignment: .top, spacing: contentSpacing) {
            // Artwork
            artworkView
                .frame(width: artworkSize, height: artworkSize)
                .cornerRadius(artworkCornerRadius)
                .shadow(radius: artworkShadowRadius)
            
            // Content info
            VStack(alignment: .leading, spacing: contentInfoSpacing) {
                Text(contentTitle)
                    .font(.system(size: titleFontSize, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(titleLineLimit)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: subtitleFontSize, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(subtitleLineLimit)
                }
                
                if let albumName = contentAlbumName, !albumName.isEmpty {
                    Text(albumName)
                        .font(.system(size: albumFontSize))
                        .foregroundColor(.secondary.opacity(0.8))
                        .lineLimit(1)
                }
                
                // Rating stars
                if let rating = review.rating, rating > 0 {
                    ratingStars(rating: rating)
                        .padding(.top, 2)
                }
            }
            
            Spacer()
        }
        .padding(contentPadding)
    }
    
    // MARK: - Review Text View
    
    private func reviewTextView(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if style != .compact {
                Divider()
                    .background(Color(.systemGray4))
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text(displayReviewText(text))
                    .font(.system(size: reviewTextFontSize, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(reviewTextLineLimit)
                    .multilineTextAlignment(.leading)
                
                if shouldShowReadMore(text) {
                    Button(showFullReview ? "Show Less" : "Read More") {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showFullReview.toggle()
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding(reviewTextPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    // MARK: - Actions View
    
    @ViewBuilder
    private var actionsView: some View {
        if style == .feed || style == .detail {
            feedActionsView
        } else if style == .reel {
            reelActionsView
        } else if showComments {
            commentActionsView
        }
    }
    
    private var feedActionsView: some View {
        HStack(spacing: 20) {
            Button(action: { toggleFavorite() }) {
                HStack(spacing: 6) {
                    Image(systemName: isFavorited ? "heart.fill" : "heart")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(isFavorited ? .red : .primary)
                    
                    if style == .detail {
                        Text(isFavorited ? "Favorited" : "Favorite")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.primary)
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            if showComments {
                Button(action: { loadComments() }) {
                    HStack(spacing: 6) {
                        Image(systemName: "bubble.right")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                        
                        if style == .detail && comments.count > 0 {
                            Text("\(comments.count)")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
            
            Button(action: { /* Share functionality */ }) {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.primary)
                    
                    if style == .detail {
                        Text("Share")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.primary)
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
    
    private var reelActionsView: some View {
        VStack(spacing: 24) {
            Button(action: { toggleFavorite() }) {
                Image(systemName: isFavorited ? "heart.fill" : "heart")
                    .font(.system(size: 28))
                    .foregroundColor(isFavorited ? .red : .primary)
            }
            
            if showComments {
                Button(action: { loadComments() }) {
                    Image(systemName: "bubble.right")
                        .font(.system(size: 26))
                        .foregroundColor(.primary)
                }
            }
            
            Button(action: { /* Share functionality */ }) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.primary)
            }
        }
        .padding(.trailing, 24)
        .padding(.bottom, 80)
    }
    
    private var commentActionsView: some View {
        HStack {
            Button(action: { loadComments() }) {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.right")
                        .font(.system(size: 14))
                        .foregroundColor(.blue)
                    
                    Text("Comments")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.blue)
                    
                    if comments.count > 0 {
                        Text("(\(comments.count))")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }
    
    // MARK: - Subviews
    
    private var reviewPill: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.system(size: 11))
            Text("Review")
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.orange)
        .clipShape(Capsule())
        .shadow(color: Color.orange.opacity(0.3), radius: 2, x: 0, y: 1)
    }
    
    private func ratingStars(rating: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { index in
                Image(systemName: index < rating ? "star.fill" : "star")
                    .font(.system(size: starSize))
                    .foregroundColor(index < rating ? .yellow : .secondary.opacity(0.3))
            }
        }
    }
    
    @ViewBuilder
    private var artworkView: some View {
        Group {
            switch contentType {
            case .song(let song, _):
                MusicArtworkView(song: song)
            case .album(let album, _):
                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: artworkSize * 0.25))
                                .foregroundColor(.secondary)
                        )
                }
            case .artist(let artist, _):
                Group {
                    if !artistArtworkUrl.isEmpty {
                        AsyncImage(url: URL(string: artistArtworkUrl)) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Circle()
                                .fill(Color(.systemGray5))
                                .overlay(
                                    Image(systemName: "person.2.fill")
                                        .font(.system(size: artworkSize * 0.25))
                                        .foregroundColor(.secondary)
                                )
                        }
                        .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(LinearGradient(
                                gradient: Gradient(colors: [.blue.opacity(0.3), .purple.opacity(0.3)]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                            .overlay(
                                Text(String(artist.prefix(2)).uppercased())
                                    .font(.system(size: artworkSize * 0.25, weight: .bold))
                                    .foregroundColor(.primary)
                            )
                    }
                }
            case .userFavorite(let favorite, _):
                // Handle different types within UserFavorite
                Group {
                    if let song = favorite.song {
                        MusicArtworkView(song: song)
                    } else if favorite.itemType == "artist" {
                        Group {
                            if !artistArtworkUrl.isEmpty {
                                AsyncImage(url: URL(string: artistArtworkUrl)) { image in
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Circle()
                                        .fill(Color(.systemGray5))
                                        .overlay(
                                            Image(systemName: "person.2.fill")
                                                .font(.system(size: artworkSize * 0.25))
                                                .foregroundColor(.secondary)
                                        )
                                }
                                .clipShape(Circle())
                            } else {
                                Circle()
                                    .fill(LinearGradient(
                                        gradient: Gradient(colors: [.blue.opacity(0.3), .purple.opacity(0.3)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ))
                                    .overlay(
                                        Text(String((favorite.artist ?? "A").prefix(2)).uppercased())
                                            .font(.system(size: artworkSize * 0.25, weight: .bold))
                                            .foregroundColor(.primary)
                                    )
                            }
                        }
                    } else {
                        // Album or fallback
                        Group {
                            if let metadataString = favorite.itemMetadata,
                               let metadataData = metadataString.data(using: .utf8),
                               let metadata = try? JSONDecoder().decode([String: String].self, from: metadataData),
                               let artworkUrl = metadata["albumArtUrl"], !artworkUrl.isEmpty {
                                AsyncImage(url: URL(string: artworkUrl)) { image in
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Rectangle()
                                        .fill(Color(.systemGray5))
                                        .overlay(
                                            Image(systemName: "music.note")
                                                .font(.system(size: artworkSize * 0.25))
                                                .foregroundColor(.secondary)
                                        )
                                }
                            } else {
                                Rectangle()
                                    .fill(Color(.systemGray5))
                                    .overlay(
                                        Image(systemName: getItemTypeIcon(favorite.itemType))
                                            .font(.system(size: artworkSize * 0.25))
                                            .foregroundColor(.secondary)
                                    )
                            }
                        }
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var backgroundView: some View {
        switch style {
        case .feed, .detail:
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color(.systemGray4), lineWidth: 0.8)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 3)
        case .profile:
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(.systemGray5), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 2)
        case .compact:
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(.systemGray6), lineWidth: 0.5)
                )
        case .activity:
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color(.systemGray5), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        case .reel:
            Color.clear
        }
    }
    
    // MARK: - Computed Properties
    
    private var review: UserFavorite {
        switch contentType {
        case .song(_, let favorite):
            return favorite
        case .album(_, let favorite):
            return favorite
        case .artist(_, let favorite):
            return favorite
        case .userFavorite(let favorite, _):
            return favorite
        }
    }
    
    private var profile: Profile? {
        switch contentType {
        case .userFavorite(_, let profile):
            return profile
        default:
            return nil
        }
    }
    
    private var contentTitle: String {
        switch contentType {
        case .song(let song, _):
            return song.title
        case .album(let album, _):
            return album.title
        case .artist(let artist, _):
            return artist
        case .userFavorite(let favorite, _):
            return favorite.title ?? "Unknown"
        }
    }
    
    private var contentSubtitle: String? {
        switch contentType {
        case .song(let song, _):
            return song.artist
        case .album(let album, _):
            return album.artist
        case .artist:
            return nil
        case .userFavorite(let favorite, _):
            return favorite.artist
        }
    }
    
    private var contentAlbumName: String? {
        switch contentType {
        case .song(let song, _):
            return song.album
        case .album:
            return nil
        case .artist:
            return nil
        case .userFavorite(let favorite, _):
            return favorite.album
        }
    }
    
    private var reviewContentType: ReviewContentType {
        switch contentType {
        case .song(let song, _):
            return .song(song)
        case .album(let album, _):
            return .album(album)
        case .artist(let artist, _):
            return .artist(artist)
        case .userFavorite(let favorite, _):
            if let song = favorite.song {
                return .song(song)
            } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                return .album(album)
            } else if favorite.itemType == "artist", let artist = favorite.artist {
                return .artist(artist)
            } else {
                return .artist(favorite.title ?? "Unknown")
            }
        }
    }
    
    // MARK: - Style-based Properties
    
    private var headerFontSize: CGFloat {
        switch style {
        case .feed, .detail: return 16
        case .profile: return 15
        case .compact: return 14
        case .activity: return 16
        case .reel: return 18
        }
    }
    
    private var timestampFontSize: CGFloat {
        switch style {
        case .feed, .detail: return 13
        case .profile: return 12
        case .compact: return 11
        case .activity: return 13
        case .reel: return 14
        }
    }
    
    private var titleFontSize: CGFloat {
        switch style {
        case .feed, .detail: return 18
        case .profile: return 16
        case .compact: return 14
        case .activity: return 16
        case .reel: return 22
        }
    }
    
    private var subtitleFontSize: CGFloat {
        switch style {
        case .feed, .detail: return 15
        case .profile: return 14
        case .compact: return 12
        case .activity: return 14
        case .reel: return 18
        }
    }
    
    private var albumFontSize: CGFloat {
        switch style {
        case .feed, .detail: return 13
        case .profile: return 12
        case .compact: return 11
        case .activity: return 12
        case .reel: return 16
        }
    }
    
    private var reviewTextFontSize: CGFloat {
        switch style {
        case .feed, .detail: return 14
        case .profile: return 13
        case .compact: return 12
        case .activity: return 14
        case .reel: return 16
        }
    }
    
    private var artworkSize: CGFloat {
        switch style {
        case .feed: return 90
        case .detail: return 120
        case .profile: return 80
        case .compact: return 60
        case .activity: return 80
        case .reel: return 300
        }
    }
    
    private var artworkCornerRadius: CGFloat {
        switch style {
        case .feed: return 10
        case .detail: return 12
        case .profile: return 8
        case .compact: return 6
        case .activity: return 8
        case .reel: return 20
        }
    }
    
    private var artworkShadowRadius: CGFloat {
        switch style {
        case .reel: return 6
        default: return 0
        }
    }
    
    private var starSize: CGFloat {
        switch style {
        case .feed, .detail: return 12
        case .profile: return 10
        case .compact: return 8
        case .activity: return 10
        case .reel: return 14
        }
    }
    
    private var headerPadding: EdgeInsets {
        switch style {
        case .feed, .detail: return EdgeInsets(top: 16, leading: 20, bottom: 0, trailing: 20)
        case .profile: return EdgeInsets(top: 12, leading: 16, bottom: 0, trailing: 16)
        case .compact: return EdgeInsets(top: 8, leading: 12, bottom: 0, trailing: 12)
        case .activity: return EdgeInsets(top: 20, leading: 20, bottom: 0, trailing: 20)
        case .reel: return EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
        }
    }
    
    private var contentPadding: EdgeInsets {
        switch style {
        case .feed, .detail: return EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20)
        case .profile: return EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        case .compact: return EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        case .activity: return EdgeInsets(top: 0, leading: 20, bottom: 16, trailing: 20)
        case .reel: return EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)
        }
    }
    
    private var reviewTextPadding: EdgeInsets {
        switch style {
        case .feed, .detail: return EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20)
        case .profile: return EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        case .compact: return EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        case .activity: return EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20)
        case .reel: return EdgeInsets(top: 16, leading: 24, bottom: 16, trailing: 24)
        }
    }
    
    private var contentSpacing: CGFloat {
        switch style {
        case .feed, .detail: return 16
        case .profile: return 12
        case .compact: return 8
        case .activity: return 16
        case .reel: return 16
        }
    }
    
    private var contentInfoSpacing: CGFloat {
        switch style {
        case .feed, .detail: return 4
        case .profile: return 3
        case .compact: return 2
        case .activity: return 4
        case .reel: return 4
        }
    }
    
    private var titleLineLimit: Int {
        switch style {
        case .compact: return 1
        case .reel: return 2
        default: return 2
        }
    }
    
    private var subtitleLineLimit: Int {
        switch style {
        case .compact: return 1
        default: return 1
        }
    }
    
    private var reviewTextLineLimit: Int? {
        if let maxLines = maxReviewLines {
            return maxLines
        }
        
        switch style {
        case .feed: return showFullReview ? nil : 3
        case .detail: return nil
        case .profile: return showFullReview ? nil : 2
        case .compact: return 1
        case .activity: return showFullReview ? nil : 3
        case .reel: return showFullReview ? nil : 4
        }
    }
    
    // MARK: - Helper Methods
    
    private func displayReviewText(_ text: String) -> String {
        guard let lineLimit = reviewTextLineLimit, !showFullReview else { return text }
        
        let maxLength = lineLimit * 100 // Rough estimate
        if text.count > maxLength {
            let index = text.index(text.startIndex, offsetBy: maxLength)
            return String(text[..<index]) + "..."
        }
        return text
    }
    
    private func shouldShowReadMore(_ text: String) -> Bool {
        guard let lineLimit = reviewTextLineLimit else { return false }
        let maxLength = lineLimit * 100
        return text.count > maxLength
    }
    
    private func getItemTypeIcon(_ itemType: String) -> String {
        switch itemType.lowercased() {
        case "song":
            return "music.note"
        case "album":
            return "square.stack"
        case "artist":
            return "person.wave.2"
        default:
            return "star"
        }
    }
    
    private func loadAdditionalData() {
        // Load artist artwork if needed
        if case .artist(let artist, _) = contentType, artistArtworkUrl.isEmpty {
            Task {
                artistArtworkUrl = await ArtistArtworkService.shared.getArtworkUrl(for: artist)
            }
        } else if case .userFavorite(let favorite, _) = contentType,
                  favorite.itemType == "artist",
                  artistArtworkUrl.isEmpty {
            Task {
                artistArtworkUrl = await ArtistArtworkService.shared.getArtworkUrl(for: favorite.artist ?? "")
            }
        }
        
        // Check if favorited
        checkIfFavorited()
    }
    
    private func checkIfFavorited() {
        switch contentType {
        case .song(let song, _):
            isFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
        case .album(let album, _):
            isFavorited = profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id })
        case .artist(let artist, _):
            isFavorited = profileViewModel.favoriteArtists.contains(artist)
        case .userFavorite(let favorite, _):
            switch favorite.itemType {
            case "song":
                if let song = favorite.song {
                    isFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
                }
            case "album":
                if let album = favorite.toAlbum() {
                    isFavorited = profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id })
                }
            case "artist":
                if let artist = favorite.artist {
                    isFavorited = profileViewModel.favoriteArtists.contains(artist)
                }
            default:
                isFavorited = false
            }
        }
    }
    
    private func toggleFavorite() {
        Task {
            switch contentType {
            case .song(let song, _):
                if isFavorited {
                    await profileViewModel.removeFavoriteSong(song)
                } else {
                    await profileViewModel.addFavoriteSong(song)
                }
            case .album(let album, _):
                if isFavorited {
                    await profileViewModel.removeFavoriteAlbum(album)
                } else {
                    await profileViewModel.addFavoriteAlbum(album)
                }
            case .artist(let artist, _):
                if isFavorited {
                    await profileViewModel.removeFavoriteArtist(artist)
                } else {
                    await profileViewModel.addFavoriteArtist(artist)
                }
            case .userFavorite(let favorite, _):
                switch favorite.itemType {
                case "song":
                    if let song = favorite.song {
                        if isFavorited {
                            await profileViewModel.removeFavoriteSong(song)
                        } else {
                            await profileViewModel.addFavoriteSong(song)
                        }
                    }
                case "album":
                    if let album = favorite.toAlbum() {
                        if isFavorited {
                            await profileViewModel.removeFavoriteAlbum(album)
                        } else {
                            await profileViewModel.addFavoriteAlbum(album)
                        }
                    }
                case "artist":
                    if let artist = favorite.artist {
                        if isFavorited {
                            await profileViewModel.removeFavoriteArtist(artist)
                        } else {
                            await profileViewModel.addFavoriteArtist(artist)
                        }
                    }
                default:
                    break
                }
            }
            
            await MainActor.run {
                checkIfFavorited()
            }
        }
    }
    
    private func loadComments() {
        guard showComments else { return }
        
        isLoadingComments = true
        
        Task {
            do {
                let loadedComments = try await ReviewCommentService.shared.getComments(for: review)
                await MainActor.run {
                    comments = loadedComments
                    isLoadingComments = false
                    onCommentTapped?()
                }
            } catch {
                await MainActor.run {
                    isLoadingComments = false
                    // Handle error silently for now
                }
            }
        }
    }
    
    private func deleteReview() {
        Task {
            do {
                try await reviewManager.deleteReview(for: reviewContentType.item)
                await MainActor.run {
                    onDeleteTapped?()
                }
            } catch {
                // Error handling is done in ReviewManager
            }
        }
    }
}

// MARK: - Preview

struct ReviewCard_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            ReviewCard(
                contentType: .userFavorite(
                    UserFavorite(
                        id: UUID(),
                        userId: "user1",
                        itemType: "song",
                        itemId: "song1",
                        title: "Sample Song",
                        artist: "Sample Artist",
                        album: "Sample Album",
                        rating: 5,
                        review: "This is a great song with meaningful lyrics and excellent production quality.",
                        itemMetadata: nil,
                        createdAt: Date()
                    ),
                    Profile(
                        id: "user1",
                        username: "sampleuser",
                        display_name: "Sample User",
                        avatar_url: nil,
                        bio: nil,
                        created_at: nil,
                        theme_preference: nil,
                        notification_settings: nil,
                        privacy_settings: nil,
                        website_links: nil,
                        name: nil,
                        provider: nil,
                        password: nil
                    )
                ),
                style: .feed
            )
            .padding()
            
            ReviewCard(
                contentType: .userFavorite(
                    UserFavorite(
                        id: UUID(),
                        userId: "user2",
                        itemType: "album",
                        itemId: "album1",
                        title: "Sample Album",
                        artist: "Sample Artist",
                        album: nil,
                        rating: 4,
                        review: "A solid album.",
                        itemMetadata: nil,
                        createdAt: Date()
                    ),
                    Profile(
                        id: "user2",
                        username: "user2",
                        display_name: "User Two",
                        avatar_url: nil,
                        bio: nil,
                        created_at: nil,
                        theme_preference: nil,
                        notification_settings: nil,
                        privacy_settings: nil,
                        website_links: nil,
                        name: nil,
                        provider: nil,
                        password: nil
                    )
                ),
                style: .compact
            )
            .padding()
            
            Spacer()
        }
    }
}