import SwiftUI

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
                            .font(.system(size: 16, weight: .bold))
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
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else if let errorMessage = errorMessage {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 32))
                        .foregroundColor(.orange)
                    Text("Failed to load reviews")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text(errorMessage)
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else if reviews.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "star")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No reviews yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("Add reviews to see them here")
                        .font(.system(size: 14, design: .rounded))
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
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Album artwork
                albumArtworkView
                    .aspectRatio(contentMode: .fill)
                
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
                                    .font(.system(size: 8))
                                    .foregroundColor(.yellow)
                                Text("\(Int(round(rating)))")
                                    .font(.system(size: 8, weight: .bold))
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
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                        
                        if let subtitle = contentSubtitle {
                            Text(subtitle)
                                .font(.system(size: 8, weight: .medium))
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
    
    private var albumArtworkView: some View {
        Group {
            switch review.itemType {
            case "song":
                if let song = review.toSong() {
                    MusicArtworkView(song: song)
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
                    MusicArtworkView(song: albumSong)
                } else {
                    fallbackArtwork
                }
            case "artist":
                if let metadata = review.itemMetadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let artUrl = json["artistArtUrl"] as? String,
                   !artUrl.isEmpty {
                    CachedAsyncImage(urlString: artUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        fallbackArtwork
                    }
                } else {
                    fallbackArtwork
                }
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
                    .font(.system(size: 16))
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
                                CachedAsyncImage(urlString: result.artworkUrl) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color(.systemGray5)
                                }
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
                let songs = try await MusicServiceManager.shared.search(query: searchText)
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