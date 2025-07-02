import SwiftUI

struct PriorityFeedCard: View {
    // This card can display either a shared song or a review
    let listeningHistory: ListeningHistory?
    let userFavorite: UserFavorite?
    let profile: Profile
    let onProfileTapped: (() -> Void)?
    let onCardTapped: (() -> Void)?
    
    // Extracted properties for easier access
    private var songTitle: String
    private var artistName: String
    private var albumArtUrl: String
    private var shareType: ShareType?
    private var shareMessage: String?
    private var reviewText: String?
    private var rating: Int?
    private var timestamp: Date
    
    init(listeningHistory: ListeningHistory, onProfileTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil) {
        self.listeningHistory = listeningHistory
        self.userFavorite = nil
        self.onProfileTapped = onProfileTapped
        self.onCardTapped = onCardTapped
        
        guard let user = listeningHistory.user, let song = listeningHistory.song else {
            // This should not happen if data is fetched correctly
            self.profile = Profile(id: "", username: "Unknown", display_name: "Unknown", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
            self.songTitle = "Unknown Song"
            self.artistName = "Unknown Artist"
            self.albumArtUrl = ""
            self.timestamp = Date()
            print("🚨 [PriorityFeedCard] Missing user or song data in listeningHistory!")
            return
        }
        
        self.profile = user
        self.songTitle = song.title
        self.artistName = song.artist
        self.albumArtUrl = song.albumArtUrl
        self.shareType = listeningHistory.shareType
        self.shareMessage = listeningHistory.shareMessage
        self.reviewText = nil
        self.rating = nil
        self.timestamp = listeningHistory.timestamp
        
        // Add detailed logging to trace artwork URLs in feed cards
        print("🎵 [PriorityFeedCard] Created card for '\(song.title)' by '\(song.artist)'")
        print("🎵 [PriorityFeedCard] Artwork URL: '\(song.albumArtUrl.isEmpty ? "EMPTY" : song.albumArtUrl.prefix(100).description + "...")'")
        if song.albumArtUrl.hasPrefix("musicKit://") {
            print("🚨 [PriorityFeedCard] PROBLEM: Still receiving musicKit URL! '\(song.albumArtUrl)'")
        }
        print("🎵 [PriorityFeedCard] Apple Music ID: '\(song.appleMusicId ?? "nil")'")
        print("🎵 [PriorityFeedCard] Spotify ID: '\(song.spotifyId ?? "nil")'")
    }
    
    init(review: UserFavorite, profile: Profile, onProfileTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil) {
        self.listeningHistory = nil
        self.userFavorite = review
        self.profile = profile
        self.onProfileTapped = onProfileTapped
        self.onCardTapped = onCardTapped
        
        self.songTitle = review.title ?? "Unknown"
        self.artistName = review.artist ?? "Unknown"
        self.albumArtUrl = "" // Default value
        if let metadataString = review.itemMetadata,
           let metadataData = metadataString.data(using: .utf8),
           let metadata = try? JSONDecoder().decode([String: String].self, from: metadataData) {
            self.albumArtUrl = metadata["albumArtUrl"] ?? ""
        }
        self.shareType = nil
        self.shareMessage = nil
        self.reviewText = review.review
        self.rating = review.rating
        self.timestamp = review.createdAt
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: User Info + Timestamp
            headerView
            
            // Body: Song Info
            bodyView
            
            // Footer: Message or Review - moved above action bar
            if shareMessage != nil || reviewText != nil {
                reviewContentView
            }
            
            // Divider before action bar
            if shareMessage != nil || reviewText != nil {
                Divider()
                    .background(Color(.systemGray4))
            }
            
            // Instagram-style Action Bar - moved below review content
            InstagramActionBar(feedItem: feedItemFromCard)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color(.systemGray5), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 4)
        .contentShape(Rectangle())
        .onTapGesture {
            onCardTapped?()
        }
    }
    
    private var headerView: some View {
        HStack {
            // Tappable profile section
            Button(action: {
                onProfileTapped?()
            }) {
                HStack {
                    ProfileAvatar.medium(avatarUrl: profile.avatar_url)
                    VStack(alignment: .leading) {
                        Text(profile.display_name ?? profile.username ?? "Unknown")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(.primary)
                        Text(timestamp, style: .time)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(onProfileTapped == nil)
            // Add a subtle visual indicator that the profile is tappable
            .opacity(onProfileTapped != nil ? 1.0 : 1.0)
            
            Spacer()
            if let shareType = shareType {
                shareTypePill(for: shareType)
            } else if reviewText != nil {
                reviewPill
            }
        }
        .padding(20)
    }
    
    private var bodyView: some View {
        HStack(spacing: 16) {
            // Use MusicArtworkView instead of CachedAsyncImage for proper music artwork handling
            if let song = listeningHistory?.song {
                MusicArtworkView(song: song)
                    .frame(width: 80, height: 80)
                    .cornerRadius(8)
            } else if let userFavorite = userFavorite {
                // For reviews, create MusicArtworkView with available data
                MusicArtworkView(
                    artworkURL: albumArtUrl,
                    appleMusicId: extractAppleMusicId(from: userFavorite),
                    spotifyId: extractSpotifyId(from: userFavorite)
                )
                .frame(width: 80, height: 80)
                .cornerRadius(8)
            } else {
                // Fallback to basic image loading
                CachedAsyncImage(urlString: albumArtUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color(.systemGray5)
                }
                .frame(width: 80, height: 80)
                .cornerRadius(8)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(songTitle)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .lineLimit(2)
                Text(artistName)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                if let rating = rating {
                    starRating(rating)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
    
    // Helper methods to extract service IDs from UserFavorite metadata
    private func extractAppleMusicId(from favorite: UserFavorite) -> String? {
        guard let metadataString = favorite.itemMetadata,
              let metadataData = metadataString.data(using: .utf8),
              let metadata = try? JSONDecoder().decode([String: String].self, from: metadataData) else {
            return nil
        }
        return metadata["appleMusicId"]?.isEmpty == false ? metadata["appleMusicId"] : nil
    }
    
    private func extractSpotifyId(from favorite: UserFavorite) -> String? {
        guard let metadataString = favorite.itemMetadata,
              let metadataData = metadataString.data(using: .utf8),
              let metadata = try? JSONDecoder().decode([String: String].self, from: metadataData) else {
            return nil
        }
        return metadata["spotifyId"]?.isEmpty == false ? metadata["spotifyId"] : nil
    }
    
    @ViewBuilder
    private var reviewContentView: some View {
        HStack {
            if let shareMessage = shareMessage, !shareMessage.isEmpty {
                Text(shareMessage)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .padding(20)
            } else if let reviewText = reviewText, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .padding(20)
            }
            Spacer()
        }
    }
    
    private func shareTypePill(for type: ShareType) -> some View {
        HStack(spacing: 6) {
            Image(systemName: type.icon)
            Text(type.displayName)
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
        .foregroundColor(type.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(type.color.opacity(0.1))
        .clipShape(Capsule())
    }
    
    private var reviewPill: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.bubble")
            Text("Review")
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
        .foregroundColor(.amber)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.amber.opacity(0.1))
        .clipShape(Capsule())
    }
    
    private func starRating(_ rating: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { index in
                Image(systemName: index < rating ? "star.fill" : "star")
                    .font(.system(size: 12))
                    .foregroundColor(.amber)
            }
        }
        .padding(.top, 2)
    }
    
    // Helper to create FeedItem for action bar
    private var feedItemFromCard: FeedItem {
        if let listeningHistory = listeningHistory {
            return .listening(listeningHistory)
        } else if let userFavorite = userFavorite {
            return .review(userFavorite, profile)
        } else {
            // Fallback - shouldn't happen
            return .listening(ListeningHistory(
                id: UUID(),
                userId: UUID(),
                songId: UUID(),
                platformId: nil,
                timestamp: Date(),
                durationSeconds: nil,
                importedAt: nil,
                source: "unknown",
                externalReference: nil,
                shareType: .routine,
                shareMessage: nil,
                isPromoted: false,
                user: nil,
                song: nil,
                platform: nil
            ))
        }
    }
}

extension ShareType {
    var displayName: String {
        switch self {
        case .discovery: return "Discovery"
        case .recommendation: return "Recommended"
        case .favorite: return "Favorite"
        case .routine: return "Listened" // Should not be shown
        }
    }
    
    var icon: String {
        switch self {
        case .discovery: return "sparkles"
        case .recommendation: return "hand.thumbsup.fill"
        case .favorite: return "heart.fill"
        case .routine: return "headphones"
        }
    }
    
    var color: Color {
        switch self {
        case .discovery: return .purple
        case .recommendation: return .blue
        case .favorite: return .pink
        case .routine: return .secondary
        }
    }
}

// MARK: - Instagram-style Action Bar
struct InstagramActionBar: View {
    let feedItem: FeedItem
    @State private var isFavorited = false
    @State private var isLikeAnimating = false
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    
    var body: some View {
        HStack(spacing: 20) {
            // Heart/Like button
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    isLikeAnimating = true
                    isFavorited.toggle()
                }
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    isLikeAnimating = false
                }
                
                handleFavorite()
            } label: {
                Image(systemName: isFavorited ? "heart.fill" : "heart")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(isFavorited ? .red : .primary)
                    .scaleEffect(isLikeAnimating ? 1.2 : 1.0)
            }
            
            // Comment button
            Button {
                // Handle comment action
            } label: {
                Image(systemName: "bubble.right")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(.primary)
            }
            
            // Share button  
            Button {
                // Handle share action
            } label: {
                Image(systemName: "paperplane")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(.primary)
            }
            
            Spacer()
        }
        .onAppear {
            checkIfFavorited()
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
                if let artistName = fav.artist {
                    isFavorited = profileViewModel.favoriteArtists.contains(artistName)
                }
            default:
                isFavorited = false
            }
        default:
            isFavorited = false
        }
    }
    
    private func handleFavorite() {
        Task {
            switch feedItem {
            case .listening(let history):
                if let song = history.song {
                    if isFavorited {
                        await profileViewModel.addFavoriteSong(song)
                    } else {
                        await profileViewModel.removeFavoriteSong(song)
                    }
                }
            case .review(let fav, _):
                switch fav.itemType {
                case "song":
                    if let song = fav.toSong() {
                        if isFavorited {
                            await profileViewModel.addFavoriteSong(song)
                        } else {
                            await profileViewModel.removeFavoriteSong(song)
                        }
                    }
                case "album":
                    if let album = fav.toAlbum() {
                        if isFavorited {
                            await profileViewModel.addFavoriteAlbum(album)
                        } else {
                            await profileViewModel.removeFavoriteAlbum(album)
                        }
                    }
                case "artist":
                    if let artistName = fav.artist {
                        if isFavorited {
                            await profileViewModel.addFavoriteArtist(artistName)
                        } else {
                            await profileViewModel.removeFavoriteArtist(artistName)
                        }
                    }
                default:
                    break
                }
            default:
                break
            }
        }
    }
}

// MARK: - Feed Card Content Only (no header/actions)
struct FeedCardContent: View {
    let songTitle: String
    let artistName: String  
    let albumArtUrl: String
    let reviewText: String?
    let shareMessage: String?
    let rating: Int?
    // Store service IDs for MusicArtworkView fallbacks
    let appleMusicId: String?
    let spotifyId: String?
    
    init(listeningHistory: ListeningHistory) {
        self.songTitle = listeningHistory.song?.title ?? "Unknown Song"
        self.artistName = listeningHistory.song?.artist ?? "Unknown Artist"
        self.albumArtUrl = listeningHistory.song?.albumArtUrl ?? ""
        self.reviewText = nil
        self.shareMessage = listeningHistory.shareMessage
        self.rating = nil
        // Extract service IDs from the Song object
        self.appleMusicId = listeningHistory.song?.appleMusicId
        self.spotifyId = listeningHistory.song?.spotifyId
        
        // Add detailed logging to trace artwork URLs in feed cards
        print("🃏 [FeedCardContent] Created for '\(songTitle)' by '\(artistName)'")
        print("🃏 [FeedCardContent] Raw albumArtUrl from song: '\(listeningHistory.song?.albumArtUrl ?? "nil")'")
        if let song = listeningHistory.song, song.albumArtUrl.hasPrefix("musicKit://") {
            print("🚨 [FeedCardContent] CRITICAL: Received musicKit URL! '\(song.albumArtUrl)'")
            print("🚨 [FeedCardContent] Song ID: '\(song.id)', Apple Music ID: '\(song.appleMusicId ?? "nil")', Spotify ID: '\(song.spotifyId ?? "nil")'")
        }
        print("🃏 [FeedCardContent] Final albumArtUrl: '\(albumArtUrl.isEmpty ? "EMPTY" : albumArtUrl.prefix(100).description + "...")'")
    }
    
    init(review: UserFavorite) {
        self.songTitle = review.title ?? "Unknown"
        self.artistName = review.artist ?? "Unknown"
        self.reviewText = review.review
        self.shareMessage = nil
        self.rating = review.rating
        
        // Extract album art and service IDs from metadata
        var artUrl = ""
        var appleMusicIdFromMeta: String? = nil
        var spotifyIdFromMeta: String? = nil
        
        if let metadataString = review.itemMetadata,
           let metadataData = metadataString.data(using: .utf8),
           let metadata = try? JSONDecoder().decode([String: String].self, from: metadataData) {
            artUrl = metadata["albumArtUrl"] ?? ""
            appleMusicIdFromMeta = metadata["appleMusicId"]?.isEmpty == false ? metadata["appleMusicId"] : nil
            spotifyIdFromMeta = metadata["spotifyId"]?.isEmpty == false ? metadata["spotifyId"] : nil
        }
        
        self.albumArtUrl = artUrl
        self.appleMusicId = appleMusicIdFromMeta
        self.spotifyId = spotifyIdFromMeta
        
        // Add logging for review metadata
        print("🃏 [FeedCardContent] Created review card for '\(songTitle)' by '\(artistName)'")
        print("🃏 [FeedCardContent] Review albumArtUrl: '\(artUrl.isEmpty ? "EMPTY" : artUrl.prefix(100).description + "...")'")
        print("🃏 [FeedCardContent] Review Apple Music ID: '\(appleMusicIdFromMeta ?? "nil")', Spotify ID: '\(spotifyIdFromMeta ?? "nil")'")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Song Info
            HStack(spacing: 16) {
                // Use MusicArtworkView instead of CachedAsyncImage for proper music artwork handling
                MusicArtworkView(
                    artworkURL: albumArtUrl,
                    appleMusicId: appleMusicId,
                    spotifyId: spotifyId
                )
                .frame(width: 80, height: 80)
                .cornerRadius(8)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(songTitle)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .lineLimit(2)
                    Text(artistName)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                    if let rating = rating {
                        starRating(rating)
                    }
                }
                Spacer()
            }
            
            // Message or Review Text
            if let shareMessage = shareMessage, !shareMessage.isEmpty {
                Text(shareMessage)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .padding(16)
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
            } else if let reviewText = reviewText, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .padding(16)
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
            }
        }
    }
    
    private func starRating(_ rating: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { index in
                Image(systemName: index < rating ? "star.fill" : "star")
                    .font(.system(size: 12))
                    .foregroundColor(.amber)
            }
        }
        .padding(.top, 2)
    }
} 
