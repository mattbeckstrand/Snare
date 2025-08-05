import SwiftUI
import Kingfisher
import Foundation

struct PriorityFeedCard: View {
    // This card can display either a shared song, review, or repost
    let listeningHistory: ListeningHistory?
    let userFavorite: UserFavorite?
    let repost: Repost?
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
    private var rating: Double?
    private var timestamp: Date
    
    // Artist review helpers
    private let isArtistReview: Bool
    
    // Repost helpers
    private let isRepost: Bool
    private let reposterProfile: Profile?
    private let originalContentType: String?

    @State private var artistArtworkUrl: String = ""
    
    // Display helper for truncated review preview
    private var previewReviewText: String? {
        guard let text = reviewText else { return nil }
        if text.count > 140 {
            let index = text.index(text.startIndex, offsetBy: 140)
            return String(text[..<index]) + "…"
        }
        return text
    }
    
    init(listeningHistory: ListeningHistory, onProfileTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil) {
        self.listeningHistory = listeningHistory
        self.userFavorite = nil
        self.repost = nil
        self.onProfileTapped = onProfileTapped
        self.onCardTapped = onCardTapped
        
        guard let user = listeningHistory.user, let song = listeningHistory.song else {
            // This should not happen if data is fetched correctly
            self.profile = Profile(id: "", username: "Unknown", display_name: "Unknown", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
            self.songTitle = "Unknown Song"
            self.artistName = "Unknown Artist"
            self.albumArtUrl = ""
            self.shareType = nil
            self.shareMessage = nil
            self.reviewText = nil
            self.rating = nil
            self.timestamp = Date()
            self.isArtistReview = false
            self.isRepost = false
            self.reposterProfile = nil
            self.originalContentType = nil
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
        self.isArtistReview = false
        self.isRepost = false
        self.reposterProfile = nil
        self.originalContentType = nil
    }
    
    init(review: UserFavorite, profile: Profile, onProfileTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil) {
        self.listeningHistory = nil
        self.userFavorite = review
        self.repost = nil
        self.profile = profile
        self.onProfileTapped = onProfileTapped
        self.onCardTapped = onCardTapped
        
        self.isArtistReview = review.itemType == "artist"
        
        // Prioritize song relationship data over metadata
        if let song = review.song {
            // Use clean song data
            self.songTitle = song.title
            self.artistName = song.artist
            self.albumArtUrl = song.albumArtUrl
        } else if !isArtistReview {
            // Fallback to metadata (old way)
            self.songTitle = review.title ?? "Unknown"
            self.artistName = review.artist ?? "Unknown"
            self.albumArtUrl = ""
            if let metadataString = review.itemMetadata,
               let metadataData = metadataString.data(using: .utf8),
               let metadata = try? JSONDecoder().decode([String: String].self, from: metadataData) {
                self.albumArtUrl = metadata["albumArtUrl"] ?? ""
            }
        } else {
            // Artist review
            self.songTitle = review.title ?? review.artist ?? "Unknown Artist"
            self.artistName = ""
            self.albumArtUrl = "" // will load via service
        }
        
        self.shareType = nil
        self.shareMessage = nil
        self.reviewText = review.review
        self.rating = review.rating
        self.timestamp = review.createdAt
        self.isRepost = false
        self.reposterProfile = nil
        self.originalContentType = nil
    }
    
    init(repost: Repost, onProfileTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil) {
        self.listeningHistory = nil
        self.userFavorite = nil
        self.repost = repost
        self.onProfileTapped = onProfileTapped
        self.onCardTapped = onCardTapped
        
        // For reposts, we need to extract content from the reposted item
        self.reposterProfile = repost.user
        self.isRepost = true
        self.originalContentType = repost.contentType.rawValue
        
        // Extract content based on repost type
        switch repost.contentType {
        case .review:
            if let review = repost.content {
                self.profile = review.user ?? Profile(id: "", username: "Unknown", display_name: "Unknown", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
                self.isArtistReview = review.itemType == "artist"
                
                if let song = review.song {
                    self.songTitle = song.title
                    self.artistName = song.artist
                    self.albumArtUrl = song.albumArtUrl
                } else if !isArtistReview {
                    self.songTitle = review.title ?? "Unknown"
                    self.artistName = review.artist ?? "Unknown"
                    self.albumArtUrl = ""
                    if let metadataString = review.itemMetadata,
                       let metadataData = metadataString.data(using: .utf8),
                       let metadata = try? JSONDecoder().decode([String: String].self, from: metadataData) {
                        self.albumArtUrl = metadata["albumArtUrl"] ?? ""
                    }
                } else {
                    self.songTitle = review.title ?? review.artist ?? "Unknown Artist"
                    self.artistName = ""
                    self.albumArtUrl = ""
                }
                
                self.shareType = nil
                self.shareMessage = nil
                self.reviewText = review.review
                self.rating = review.rating
                self.timestamp = review.createdAt
                
            } else {
                // Fallback if review content is not available
                self.profile = Profile(id: "", username: "Unknown", display_name: "Unknown", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
                self.songTitle = "Unknown"
                self.artistName = "Unknown"
                self.albumArtUrl = ""
                self.shareType = nil
                self.shareMessage = nil
                self.reviewText = nil
                self.rating = nil
                self.timestamp = repost.createdAt
                self.isArtistReview = false
            }
            
        case .discovery:
            if let discovery = repost.discovery {
                self.profile = discovery.user ?? Profile(id: "", username: "Unknown", display_name: "Unknown", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
                self.isArtistReview = false
                
                if let song = discovery.toSong() {
                    self.songTitle = song.title
                    self.artistName = song.artist
                    self.albumArtUrl = song.albumArtUrl
                } else {
                    self.songTitle = discovery.title ?? "Unknown"
                    self.artistName = discovery.artist ?? "Unknown"
                    self.albumArtUrl = ""
                }
                
                self.shareType = nil
                self.shareMessage = discovery.message
                self.reviewText = nil
                self.rating = nil
                self.timestamp = discovery.createdAt
                
            } else {
                // Fallback if discovery content is not available
                self.profile = Profile(id: "", username: "Unknown", display_name: "Unknown", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
                self.songTitle = "Unknown"
                self.artistName = "Unknown"
                self.albumArtUrl = ""
                self.shareType = nil
                self.shareMessage = nil
                self.reviewText = nil
                self.rating = nil
                self.timestamp = repost.createdAt
                self.isArtistReview = false
            }
            
        case .comment:
            // Comments are not supported in priority feed cards
            self.profile = Profile(id: "", username: "Unknown", display_name: "Unknown", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil)
            self.songTitle = "Unknown"
            self.artistName = "Unknown"
            self.albumArtUrl = ""
            self.shareType = nil
            self.shareMessage = nil
            self.reviewText = nil
            self.rating = nil
            self.timestamp = repost.createdAt
            self.isArtistReview = false
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            headerView
                .padding(.horizontal, 20)
                .padding(.top, 16)
            
            // Body
            bodyView
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            
            // Optional Message / Review Text
            if shareMessage != nil || reviewText != nil {
                Divider().background(Color(.systemGray5))
                reviewContentView
            }
            
            // Social counts for reviews
            if userFavorite != nil {
                Divider().background(Color(.systemGray5))
                HStack(spacing: 16) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.red)
                    Text("\(likeCount)")
                        .appTextStyle(.caption)

                    Image(systemName: "message")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    Text("\(commentCount)")
                        .appTextStyle(.caption)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
        }
        .background(Color(.systemBackground))
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color(.systemGray4), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 3)
        .contentShape(Rectangle())
        .onTapGesture {
            onCardTapped?()
        }
        .onAppear {
            loadCounts()
        }
        .onReceive(socialStateManager.reviewStatePublisher(for: userFavorite?.id.uuidString ?? "")) { state in
            // Update local state from social state manager
            likeCount = state.likeCount
            commentCount = state.commentCount
            isLiked = state.isLiked
            isReposted = state.isReposted
            repostCount = state.repostCount
        }

    }
    
    private var headerView: some View {
        HStack {
            // Tappable profile section
            HStack {
                if let userID = UUID(uuidString: profile.id) {
                    NavigationLink(destination: UserProfileView(userID: userID)) {
                        HStack {
                            ProfileAvatar.medium(
                                avatarUrl: profile.avatar_url, 
                                userId: profile.id
                            )
                            VStack(alignment: .leading) {
                                Text(profile.display_name ?? profile.username ?? "Unknown")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.primary)
                                                            Text(timestamp, style: .time)
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                            }
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    HStack {
                        ProfileAvatar.medium(
                            avatarUrl: profile.avatar_url, 
                            userId: profile.id
                        )
                        VStack(alignment: .leading) {
                            Text(profile.display_name ?? profile.username ?? "Unknown")
                                .appTextStyle(.secondary)
                                .foregroundColor(.primary)
                            Text(timestamp, style: .time)
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .disabled(onProfileTapped == nil)
            // Add a subtle visual indicator that the profile is tappable
            .opacity(onProfileTapped != nil ? 1.0 : 1.0)
            
            Spacer()
            
            // Show appropriate pill based on content type
            if isRepost {
                repostPill
            } else if let shareType = shareType {
                shareTypePill(for: shareType)
            } else if reviewText != nil {
                reviewPill
            }
        }
    }
    
    private var bodyView: some View {
        return HStack(alignment: .top, spacing: 16) {
            // Artwork
            if let userFavorite = userFavorite {
                if userFavorite.itemType == "artist" {
                    // Artist review: use simple artist name approach like working profile views
                    let artistName = userFavorite.artist ?? userFavorite.title ?? userFavorite.itemId
                    ArtistArtworkView(artistName: artistName, artworkUrl: artistArtworkUrl)
                        .onAppear {
                            if artistArtworkUrl.isEmpty {
                                Task {
                                    let url = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
                                    await MainActor.run { self.artistArtworkUrl = url }
                                }
                            }
                        }
                        .frame(width: 90, height: 90)
                        .cornerRadius(10)
                } else if userFavorite.itemType == "album" {
                    // Album review: use toAlbum() method for consistent loading
                    if let album = userFavorite.toAlbum() {
                        KFImage(URL(string: album.artworkUrl))
                            .placeholder {
                                Rectangle().fill(Color.gray.opacity(0.1))
                                    .overlay(
                                        Image(systemName: "opticaldisc")
                                            .font(.system(size: 24))
                                            .foregroundColor(.gray)
                                    )
                            }
                            .fade(duration: 0.25)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                        .frame(width: 90, height: 90)
                        .cornerRadius(10)
                    } else {
                        Rectangle().fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            )
                            .frame(width: 90, height: 90)
                            .cornerRadius(10)
                    }
                } else if userFavorite.itemType == "song" {
                    // Song review: use MusicArtworkView for consistent loading
                    if let song = userFavorite.toSong() {
                        MusicArtworkView(song: song)
                            .frame(width: 90, height: 90)
                            .cornerRadius(10)
                    } else {
                        Rectangle().fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            )
                            .frame(width: 90, height: 90)
                            .cornerRadius(10)
                    }
                }
            } else if let song = listeningHistory?.song {
                MusicArtworkView(song: song)
                    .frame(width: 90, height: 90)
                    .cornerRadius(10)
            } else if let repost = repost {
                // Handle repost artwork based on content type
                switch repost.contentType {
                case .review:
                    if let review = repost.content {
                        if review.itemType == "artist" {
                            let artistName = review.artist ?? review.title ?? review.itemId
                            ArtistArtworkView(artistName: artistName, artworkUrl: artistArtworkUrl)
                                .onAppear {
                                    if artistArtworkUrl.isEmpty {
                                        Task {
                                            let url = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
                                            await MainActor.run { self.artistArtworkUrl = url }
                                        }
                                    }
                                }
                                .frame(width: 90, height: 90)
                                .cornerRadius(10)
                        } else if let song = review.toSong() {
                            MusicArtworkView(song: song)
                                .frame(width: 90, height: 90)
                                .cornerRadius(10)
                        } else {
                            Rectangle().fill(Color.gray.opacity(0.1))
                                .overlay(
                                    Image(systemName: "music.note")
                                        .font(.system(size: 24))
                                        .foregroundColor(.gray)
                                )
                                .frame(width: 90, height: 90)
                                .cornerRadius(10)
                        }
                    }
                case .discovery:
                    if let discovery = repost.discovery, let song = discovery.toSong() {
                        MusicArtworkView(song: song)
                            .frame(width: 90, height: 90)
                            .cornerRadius(10)
                    } else {
                        Rectangle().fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            )
                            .frame(width: 90, height: 90)
                            .cornerRadius(10)
                    }
                case .comment:
                    Rectangle().fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "message")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
                        )
                        .frame(width: 90, height: 90)
                        .cornerRadius(10)
                }
            }
            
            // Text layout
            VStack(alignment: .leading, spacing: 4) {
                if let userFavorite = userFavorite {
                    if userFavorite.itemType == "artist" {
                        // Artist review: only artist name
                        Text(userFavorite.title ?? userFavorite.artist ?? "Unknown Artist")
                            .appTextStyle(.headline)
                            .lineLimit(2)
                    } else if userFavorite.itemType == "album" {
                        // Album review: album name and artist name
                        Text(userFavorite.title ?? "Unknown Album")
                            .appTextStyle(.headline)
                            .lineLimit(2)
                        Text(userFavorite.artist ?? "Unknown Artist")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                    } else if userFavorite.itemType == "song" {
                        // Song review: song name, album name, artist name
                        Text(userFavorite.title ?? "Unknown Song")
                            .appTextStyle(.headline)
                            .lineLimit(2)
                        if let metadata = userFavorite.itemMetadata,
                           let data = metadata.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let albumName = json["album"] as? String, !albumName.isEmpty {
                            Text(albumName)
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                        }
                        Text(userFavorite.artist ?? "Unknown Artist")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                    }
                    if let rating = rating, rating > 0 {
                        starRating(rating)
                    }
                } else if let song = listeningHistory?.song {
                    Text(song.title)
                        .appTextStyle(.headline)
                        .lineLimit(2)
                    Text(song.album)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                    Text(song.artist)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                } else if let repost = repost {
                    // Handle repost text content based on content type
                    switch repost.contentType {
                    case .review:
                        if let review = repost.content {
                            if review.itemType == "artist" {
                                Text(review.title ?? review.artist ?? "Unknown Artist")
                                    .appTextStyle(.headline)
                                    .lineLimit(2)
                            } else {
                                Text(review.title ?? "Unknown")
                                    .appTextStyle(.headline)
                                    .lineLimit(2)
                                if let metadata = review.itemMetadata,
                                   let data = metadata.data(using: .utf8),
                                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                                   let albumName = json["album"] as? String, !albumName.isEmpty {
                                    Text(albumName)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.secondary)
                                }
                                Text(review.artist ?? "Unknown Artist")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                            }
                            if let rating = review.rating, rating > 0 {
                                starRating(rating)
                            }
                        }
                    case .discovery:
                        if let discovery = repost.discovery {
                            Text(discovery.title ?? "Unknown")
                                .appTextStyle(.headline)
                                .lineLimit(2)
                            Text(discovery.artist ?? "Unknown Artist")
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                        }
                    case .comment:
                        Text("Comment")
                            .appTextStyle(.headline)
                            .lineLimit(2)
                    }
                }
            }
        }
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
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .padding(20)
            } else if let text = previewReviewText, !text.isEmpty {
                Text(text)
                    .appTextStyle(.secondary)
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
        .appTextStyle(.caption)
        .foregroundColor(type.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(type.color.opacity(0.1))
        .clipShape(Capsule())
    }
    
    private var reviewPill: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .appTextStyle(.footnote)
            Text("Review")
                .appTextStyle(.footnote)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.amber)
        .clipShape(Capsule())
        .shadow(color: Color.amber.opacity(0.3), radius: 2, x: 0, y: 1)
    }
    
    private var repostPill: some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .appTextStyle(.footnote)
            Text("Repost")
                .appTextStyle(.footnote)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.blue)
        .clipShape(Capsule())
        .shadow(color: Color.blue.opacity(0.3), radius: 2, x: 0, y: 1)
    }
    
    private func starRating(_ rating: Double) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                let lower = Double(index)
                let symbol: String = {
                    if rating >= lower + 1.0 {
                        return "star.fill"
                    } else if rating >= lower + 0.5 {
                        return "star.leadinghalf.filled"
                    } else {
                        return "star"
                    }
                }()
                Image(systemName: symbol)
                    .appTextStyle(.body)
                    .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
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
        } else if let repost = repost {
            return .repost(repost)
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

    // SOCIAL STATE
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLiked = false
    @State private var isLoadingLike = false
    @State private var isReposted = false
    @State private var repostCount = 0
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared
    @StateObject private var supabaseService = SupabaseService.shared

    private func loadCounts() {
        guard let fav = userFavorite else { return }
        Task {
            do {
                async let likes = supabaseService.getLikeCount(for: fav.id.uuidString)
                async let comments = reviewCommentService.getCommentCount(for: fav.id.uuidString)
                let (l, c) = try await (likes, comments)
                await MainActor.run {
                    likeCount = l
                    commentCount = c
                }
            } catch {}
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
    let rating: Double?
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
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Song Info
            HStack(spacing: 16) {
                // Use MusicArtworkView instead of KFImage for proper music artwork handling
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
                        .appTextStyle(.secondary)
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
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .padding(16)
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
            } else if let reviewText = reviewText, !reviewText.isEmpty {
                Text(reviewText)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .padding(16)
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
            }
        }
    }
    
    private func starRating(_ rating: Double) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                let lower = Double(index)
                let symbol: String = {
                    if rating >= lower + 1.0 {
                        return "star.fill"
                    } else if rating >= lower + 0.5 {
                        return "star.leadinghalf.filled"
                    } else {
                        return "star"
                    }
                }()
                Image(systemName: symbol)
                    .appTextStyle(.caption)
                    .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
            }
        }
        .padding(.top, 2)
    }
} 
