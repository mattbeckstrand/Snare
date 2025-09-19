import SwiftUI

// Bottom-sheet style detail for a feed post (discovery share or review)
struct PostDetailSheet: View {
    let feedItem: FeedItem
    
    // Local state
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    @State private var showQuickReview = false
    @State private var showComments = false
    @State private var isFavorited = false
    @State private var isLikeAnimating = false
    
    private var isOwner: Bool {
        profileViewModel.user?.id == feedItem.userId
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header
                cardContent
                actionBar
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            checkIfFavorited()
        }
        .swipeToGoBack()
        .sheet(isPresented: $showQuickReview) {
            if case .listening(let history) = feedItem, let song = history.song {
                NavigationView {
                    MediaDetailView(
                        mediaType: .song(song),
                        isOwner: true,
                        userFavorite: nil,
                        onDelete: {
                            Task {
                                try? await UnifiedReviewService.shared.deleteReview(for: song)
                            }
                            showQuickReview = false
                        },
                        onDone: {
                            showQuickReview = false
                        },
                        onUpdate: {
                            Task {
                                await profileViewModel.fetchFavorites()
                            }
                        }
                    )
                }
            }
        }
    }
    
    // MARK: ‑ Header
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            // Avatar section
            if let user = feedItem.user, let userID = UUID(uuidString: user.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar.medium(avatarUrl: user.avatar_url)
                }
                .buttonStyle(PlainButtonStyle())
            } else if let user = feedItem.user {
                ProfileAvatar.medium(avatarUrl: user.avatar_url)
            }
            
            // User info section
            VStack(alignment: .leading, spacing: 2) {
                if let user = feedItem.user {
                    Text(user.display_name ?? user.username ?? "Unknown")
                        .appTextStyle(.body)
                } else {
                    Text("Unknown")
                        .appTextStyle(.body)
                }
                Text(feedItem.timestamp, style: .time)
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            pill
        }
    }
    
    // MARK: ‑ Main Card
    @ViewBuilder
    private var cardContent: some View {
        switch feedItem {
        case .listening(let history):
            CompactFeedRow(listeningHistory: history)
        case .review(let favorite, let profile):
            UnifiedReviewView.display(favorite: favorite, profile: profile, showShadow: false, showBackground: false) // No shadow/background in sheet
        case .discovery:
            EmptyView()
        case .scenario(let scenarioWithStats):
            ScenarioCard(scenarioWithStats: scenarioWithStats)
        case .repost(let repost):
            // Show embedded content
            if let review = repost.content, let origProfile = review.user {
                UnifiedReviewView.display(favorite: review, profile: origProfile, showShadow: false, showBackground: false)
            } else if let disc = repost.discovery, let origProfile = disc.user {
                FeedDiscoveryCompactCard(discovery: disc, profile: origProfile, showShadow: false, showBackground: false)
            } else {
                EmptyView()
            }
        }
    }
    
    // MARK: ‑ Action Bar
    private var actionBar: some View {
        HStack(spacing: 24) {
            // Instagram-style Heart/Favorite button
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    isLikeAnimating = true
                    isFavorited.toggle()
                }
                
                // Reset animation after completion
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    isLikeAnimating = false
                }
                
                handleFavorite()
            } label: {
                Image(systemName: isFavorited ? "heart.fill" : "heart")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(isFavorited ? .red : .primary)
                    .scaleEffect(isLikeAnimating ? 1.3 : 1.0)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Comment button
            Button {
                showComments = true
            } label: {
                Image(systemName: "message")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(.primary)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Share/Review button (for shares only)
            if case .listening(let history) = feedItem, history.shareType != .routine {
                Button {
                    showQuickReview = true
                } label: {
                    Image(systemName: "paperplane")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundColor(.primary)
                }
                .buttonStyle(PlainButtonStyle())
            }
            
            Spacer()
            
            // Bookmark button (optional - Instagram style)
            Button {
                // Handle bookmark action
            } label: {
                Image(systemName: "bookmark")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(.primary)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 12)
    }
    
    // Pill indicating type
    @ViewBuilder
    private var pill: some View {
        switch feedItem {
        case .listening(let history):
            pillView(text: history.shareType.displayName, color: history.shareType.color)
        case .review:
            pillView(text: "Review", color: .orange)
        case .discovery:
            pillView(text: "Discovery", color: .purple)
        case .scenario:
            pillView(text: "Scenario", color: .blue)
        case .repost:
            pillView(text: "Repost", color: .blue)
        }
    }
    
    private func pillView(text: String, color: Color) -> some View {
        Text(text.uppercased())
            .appTextStyle(.caption)
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.1))
            .clipShape(Capsule())
    }
    
    private func handleFavorite() {
        switch feedItem {
        case .listening(let history):
            if let song = history.song {
                Task { await profileViewModel.addFavoriteSong(song) }
            }
        case .review(let fav, _):
            switch fav.itemType {
            case "song":
                if let song = fav.toSong() {
                    Task { await profileViewModel.addFavoriteSong(song) }
                }
            case "album":
                if let album = fav.toAlbum() {
                    Task { await profileViewModel.addFavoriteAlbum(album) }
                }
            case "artist":
                if let artist = fav.artist {
                    Task { await profileViewModel.addFavoriteArtist(artist) }
                }
            default: break
            }
        case .discovery:
            // No favorite action for discovery
            break
        case .scenario:
            // No favorite action for scenario posts
            break
        case .repost(let repost):
            if let review = repost.content {
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        Task { await profileViewModel.addFavoriteSong(song) }
                    }
                case "album":
                    if let album = review.toAlbum() {
                        Task { await profileViewModel.addFavoriteAlbum(album) }
                    }
                case "artist":
                    if let artist = review.artist {
                        Task { await profileViewModel.addFavoriteArtist(artist) }
                    }
                default: break
                }
            } else if let disc = repost.discovery {
                switch disc.itemType {
                case "song":
                    if let song = disc.toSong() {
                        Task { await profileViewModel.addFavoriteSong(song) }
                    }
                case "album":
                    if let album = disc.toAlbum() {
                        Task { await profileViewModel.addFavoriteAlbum(album) }
                    }
                case "artist":
                    if let artist = disc.artist {
                        Task { await profileViewModel.addFavoriteArtist(artist) }
                    }
                default: break
                }
            }
        }
    }
    
    private func checkIfFavorited() {
        switch feedItem {
        case .listening(let history):
            if let song = history.song {
                isFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
            }
        case .review(let fav, _):
            switch fav.itemType {
            case "song":
                if let song = fav.toSong() {
                    isFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
                }
            case "album":
                if let album = fav.toAlbum() {
                    isFavorited = profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id })
                }
            case "artist":
                if let artist = fav.artist {
                    isFavorited = profileViewModel.favoriteArtists.contains(artist)
                }
            default:
                isFavorited = false
            }
        case .discovery:
            isFavorited = false
        case .scenario:
            isFavorited = false
        case .repost(let repost):
            if let review = repost.content {
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        isFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
                    }
                case "album":
                    if let album = review.toAlbum() {
                        isFavorited = profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id })
                    }
                case "artist":
                    if let artist = review.artist {
                        isFavorited = profileViewModel.favoriteArtists.contains(artist)
                    }
                default:
                    isFavorited = false
                }
            } else if let disc = repost.discovery {
                switch disc.itemType {
                case "song":
                    if let song = disc.toSong() {
                        isFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
                    }
                case "album":
                    if let album = disc.toAlbum() {
                        isFavorited = profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id })
                    }
                case "artist":
                    if let artist = disc.artist {
                        isFavorited = profileViewModel.favoriteArtists.contains(artist)
                    }
                default:
                    isFavorited = false
                }
            }
        }
    }
} 