import SwiftUI

// Bottom-sheet style detail for a feed post (discovery share or review)
struct PostDetailSheet: View {
    let feedItem: FeedItem
    
    // Local state
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    @State private var showQuickReview = false
    @State private var showComments = false
    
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
        .sheet(isPresented: $showQuickReview) {
            if case .listening(let history) = feedItem, let song = history.song {
                QuickReviewModal(song: song, isPresented: $showQuickReview) {
                    showQuickReview = false
                    dismiss()
                }
            }
        }
    }
    
    // MARK: ‑ Header
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if let user = feedItem.user {
                ProfileAvatar.medium(avatarUrl: user.avatar_url)
                VStack(alignment: .leading, spacing: 2) {
                    Text(user.display_name ?? user.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text(feedItem.timestamp, style: .time)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                }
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
            PriorityFeedCard(listeningHistory: history, onProfileTapped: {})
        case .review(let favorite, let profile):
            PriorityFeedCard(review: favorite, profile: profile, onProfileTapped: {})
        }
    }
    
    // MARK: ‑ Action Bar
    private var actionBar: some View {
        HStack(spacing: 20) {
            // Favorite
            Button {
                handleFavorite()
            } label: {
                Image(systemName: "heart")
            }
            // Comment
            Button {
                showComments = true // placeholder – hook up comments sheet later
            } label: {
                Image(systemName: "text.bubble")
            }
            // Review (for shares only)
            if case .listening(let history) = feedItem, history.shareType != .routine {
                Button {
                    showQuickReview = true
                } label: {
                    Image(systemName: "star.bubble")
                }
            }
            Spacer()
        }
        .font(.system(size: 20))
        .padding(.vertical, 8)
    }
    
    // Pill indicating type
    @ViewBuilder
    private var pill: some View {
        switch feedItem {
        case .listening(let history):
            pillView(text: history.shareType.displayName, color: history.shareType.color)
        case .review:
            pillView(text: "Review", color: .orange)
        }
    }
    
    private func pillView(text: String, color: Color) -> some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .medium, design: .rounded))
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
        }
    }
} 