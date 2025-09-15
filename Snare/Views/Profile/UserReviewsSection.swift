import SwiftUI
import Kingfisher
import Combine

struct UserReviewsSection: View {
    @ObservedObject var viewModel: ProfileViewModel
    let onReviewTapped: (UserFavorite, Profile?) -> Void
    let onAlbumArtTapped: (UserFavorite) -> Void
    var onShowSearch: (() -> Void)? = nil // Optional closure for showing search modal
    
    @State private var reviews: [UserFavorite] = []
    @State private var profiles: [String: Profile] = [:]
    @State private var isLoading = true
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let onShowSearch = onShowSearch {
                HStack {
                    Spacer()
                    Button(action: { onShowSearch() }) {
                        Image(systemName: "magnifyingglass")
                            .appTextStyle(.body)
                            .foregroundColor(.white)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color(hex: "#134074")))
                    }
                    .padding(.trailing, 8)
                }
            }
            if isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Loading reviews...")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else if let errorMessage = errorMessage {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .appTextStyle(.title)
                        .foregroundColor(.orange)
                    Text("Failed to load reviews")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                    Text(errorMessage)
                        .appTextStyle(.secondary)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else if reviews.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "star")
                        .appTextStyle(.title)
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No reviews yet")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                    Text("Add reviews to see them here")
                        .appTextStyle(.secondary)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else {
                // Reviews grid - 4 columns
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 4), spacing: 1) {
                    ForEach(reviews, id: \.id) { review in
                        CompactReviewCard(
                            review: review,
                            profile: profiles[review.userId],
                            onTap: {
                                onReviewTapped(review, profiles[review.userId])
                            },
                            onAlbumArtTapped: {
                                onAlbumArtTapped(review)
                            }
                        )
                    }
                }
                .padding(.horizontal, 1)
            }
        }
        .onAppear {
            loadReviews()
        }
        .onReceive(NotificationCenter.default.publisher(for: .reviewUpdated)) { notification in
            if let updated = notification.object as? UserFavorite {
                // Update the changed review in place for instant UI refresh
                if let idx = self.reviews.firstIndex(where: { $0.id == updated.id }) {
                    self.reviews[idx] = updated
                    if let profile = updated.user { self.profiles[updated.userId] = profile }
                } else {
                    // If not found (e.g., not currently in page), fallback to reload
                    loadReviews()
                }
            } else {
                loadReviews()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .reviewCreated)) { _ in
            loadReviews()
        }
    }
    
    private func loadReviews() {
        Task {
            do {
                let userId = AuthService.shared.session?.user.id.uuidString ?? ""
                let fetchedReviews = try await UnifiedReviewService.shared.fetchUserReviewsExcludingDiscoveries(userId: userId, limit: 100)
                
                // Load profiles for all reviews
                var profileDict: [String: Profile] = [:]
                for review in fetchedReviews {
                    if let profile = review.user {
                        profileDict[review.userId] = profile
                    }
                }
                
                await MainActor.run {
                    self.reviews = fetchedReviews
                    self.profiles = profileDict
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }
}

// MARK: - Compact Review Card
struct CompactReviewCard: View {
    let review: UserFavorite
    let profile: Profile?
    let onTap: () -> Void
    let onAlbumArtTapped: () -> Void
    
    // State for artist artwork
    @State private var artistArtworkUrl: String = ""
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Album artwork
                albumArtworkView
                    .aspectRatio(1, contentMode: .fill)
                    .clipped()
                
                // Gradient overlay for text readability
                LinearGradient(
                    gradient: Gradient(colors: [Color.clear, Color.black.opacity(0.4)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
                
                // Rating indicator in top right
                if let rating = review.rating, rating > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .appTextStyle(.footnote)
                                    .foregroundColor(.yellow)
                                Text(formatRating(rating))
                                    .appTextStyle(.footnote)
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.7)))
                        }
                        Spacer()
                    }
                    .padding(6)
                }
                
                // Content info overlay at bottom
                VStack {
                    Spacer()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(contentTitle)
                            .appTextStyle(.footnote)
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                        
                        if let subtitle = contentSubtitle {
                            Text(subtitle)
                                .appTextStyle(.footnote)
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 6)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .buttonStyle(PlainButtonStyle())
        .onTapGesture {
            onTap()
        }
        .contextMenu {
            Button(action: onAlbumArtTapped) {
                Label("View Details", systemImage: "music.note")
            }
        }
    }
    
    private func extractArtistArtworkUrlFromMetadata(_ metadata: String?) -> String {
        guard let metadataString = metadata,
              let metadataData = metadataString.data(using: .utf8),
              let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
            return ""
        }
        
        // Try multiple possible keys for artist artwork URL
        let possibleKeys = ["artistArtUrl", "artworkUrl", "imageUrl", "image_url", "artwork_url"]
        
        for key in possibleKeys {
            if let url = metadata[key] as? String, !url.isEmpty {
                return url
            }
        }
        
        return ""
    }
    
    private var albumArtworkView: some View {
        Group {
            switch review.itemType {
            case "song":
                if let song = review.toSong() {
                    ArtworkView(item: .song(song))
                } else {
                    fallbackArtwork
                }
            case "album":
                if let album = review.toAlbum() {
                    let albumSong = Song(
                        id: UUID(),
                        title: album.title,
                        artist: album.artist,
                        album: album.title,
                        albumArtUrl: album.artworkUrl,
                        duration: 0,
                        genre: nil,
                        releaseDate: nil,
                        createdAt: Date(),
                        spotifyId: nil,
                        appleMusicId: nil,
                        previewUrl: nil,
                        externalUrls: nil,
                        playedAt: nil,
                        isrc: nil
                    )
                    ArtworkView(item: .song(albumSong))
                } else {
                    fallbackArtwork
                }
            case "artist":
                let artistName = review.artist ?? review.title ?? review.itemId
                ArtworkView(item: .artist(name: artistName, url: artistArtworkUrl.isEmpty ? extractArtistArtworkUrlFromMetadata(review.itemMetadata) : artistArtworkUrl))
                    .onAppear {
                        // First try metadata, then fall back to API if needed
                        let metadataUrl = extractArtistArtworkUrlFromMetadata(review.itemMetadata)
                        if !metadataUrl.isEmpty {
                            self.artistArtworkUrl = metadataUrl
                        } else if artistArtworkUrl.isEmpty {
                            Task {
                                let url = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
                                await MainActor.run { 
                                    self.artistArtworkUrl = url 
                                }
                            }
                        }
                    }
                    .clipped()
            default:
                fallbackArtwork
            }
        }
    }
    
    private var fallbackArtwork: some View {
        Rectangle()
            .fill(Color.gray.opacity(0.1))
            .overlay(
                Image(systemName: iconName)
                    .appTextStyle(.body)
                    .foregroundColor(.gray)
            )
    }
    
    private var iconName: String {
        switch review.itemType {
        case "song": return "music.note"
        case "album": return "opticaldisc"
        case "artist": return "person.2.fill"
        default: return "star"
        }
    }
    
    private var contentTitle: String {
        review.title ?? "Unknown"
    }
    
    private var contentSubtitle: String? {
        switch review.itemType {
        case "song":
            if let song = review.toSong() {
                return song.artist
            }
        case "album":
            if let album = review.toAlbum() {
                return album.artist
            }
        case "artist":
            return nil
        default:
            return nil
        }
        return nil
    }
}

struct ReviewSearchResultsView: View {
    var searchText: String
    var onResultSelected: (ReviewCreationModal.SearchResult) -> Void
    @State private var isLoading = false
    @State private var results: [ReviewCreationModal.SearchResult] = []
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView().padding(.top, 16)
            } else if searchText.isEmpty {
                EmptyView()
            } else if results.isEmpty {
                Text("No results found")
                    .foregroundColor(.gray)
                    .padding(.top, 16)
            } else {
                List(results) { result in
                    Button(action: { onResultSelected(result) }) {
                        HStack {
                            if !result.artworkUrl.isEmpty {
                                KFImage(URL(string: result.artworkUrl))
                                    .placeholder {
                                        Color(.systemGray5)
                                    }
                                    .fade(duration: 0.25)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                .frame(width: 40, height: 40)
                                .cornerRadius(6)
                            }
                            VStack(alignment: .leading) {
                                Text(result.title)
                                    .font(.body)
                                Text(result.subtitle)
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                }
                .listStyle(PlainListStyle())
            }
        }
        .onChange(of: searchText) { newValue in
            performSearch()
        }
        .onAppear {
            performSearch()
        }
    }
    
    private func performSearch() {
        guard !searchText.isEmpty else {
            results = []
            return
        }
        isLoading = true
        Task {
            do {
                let songs = try await UnifiedSongService.shared.searchSongs(query: searchText)
                async let spotifyAlbums = SpotifyService.shared.searchAlbums(query: searchText, limit: 10)
                async let appleMusicAlbums = AppleMusicService.shared.searchAlbums(query: searchText, limit: 10)
                let albums = try await (spotifyAlbums + appleMusicAlbums)
                let albumResults = albums.map { ReviewCreationModal.SearchResult.album($0) }
                let songResults = songs.map { ReviewCreationModal.SearchResult.song($0) }
                await MainActor.run {
                    results = songResults + albumResults
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    results = []
                    isLoading = false
                }
            }
        }
    }
} 