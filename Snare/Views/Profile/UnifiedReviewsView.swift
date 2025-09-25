import SwiftUI
import Foundation

struct UnifiedReviewsView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var showReviewCreation: Bool
    
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedReviewForDetail: UserFavorite? = nil
    @State private var pendingSongForDetail: Song? = nil
    @State private var searchText = ""
    @State private var searchResults: [ReviewCreationModal.SearchResult] = []
    @State private var selectedItem: ReviewCreationModal.SearchResult?
    @State private var showReviewModal = false
    @State private var reviewToDelete: UserFavorite? = nil
    @State private var showDeleteAlert = false
    
    private var combinedReviews: [UserFavorite] {
        return viewModel.userFavorites
    }
    
    var body: some View {
        VStack(spacing: showReviewCreation ? 20 : 0) {
            // Search bar (shown when adding review)
            if showReviewCreation {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        
                        TextField("Search for songs, albums, or artists...", text: $searchText)
                            .textFieldStyle(PlainTextFieldStyle())
                        
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                    .padding(.horizontal, 20)
                    
                    // Search results with count indicator
                    if !searchText.isEmpty && !searchResults.isEmpty {
                        // Results list
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(searchResults, id: \ .id) { result in
                                    ProfileSearchResultRow(
                                        result: result,
                                        isSelected: selectedItem?.id == result.id
                                    ) {
                                        selectedItem = result
                                        searchText = result.title
                                        // Immediately show the modal after selection
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            showReviewModal = true
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .frame(maxHeight: 200)
                    } else if !searchText.isEmpty && searchResults.isEmpty {
                        // No results found
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                            Text("No results found for '\(searchText)'")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            if combinedReviews.isEmpty {
                EmptyReviewsView()
            } else {
                // Grid Layout for Reviews (3 columns Instagram style)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0)
                ], spacing: 0) {
                    ForEach(combinedReviews) { review in
                        ReviewGridCard(review: review)
                            .environmentObject(authViewModel)
                            .onTapGesture {
                                handleReviewTap(review)
                            }
                            .onLongPressGesture {
                                reviewToDelete = review
                                showDeleteAlert = true
                            }
                    }
                }
            }
        }
        .onChange(of: searchText) { newValue in
            performSearch(query: newValue)
        }
        .alert("Delete Review", isPresented: $showDeleteAlert) {
            Button("Cancel", role: .cancel) {
                reviewToDelete = nil
            }
            Button("Delete", role: .destructive) {
                if let review = reviewToDelete {
                    Task {
                        await deleteReview(review)
                        await viewModel.forceRefreshUserFavorites()
                    }
                }
                reviewToDelete = nil
            }
        } message: {
            if let review = reviewToDelete {
                Text("Are you sure you want to delete your review of '\(review.title ?? "Unknown")'? This action cannot be undone.")
            }
        }
        .fullScreenCover(isPresented: $showReviewModal) {
            if let item = selectedItem {
                Group {
                    switch item {
                    case .song(let song):
                        UnifiedReviewView.create(
                            for: song,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.forceRefreshUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .album(let album):
                        UnifiedReviewView.create(
                            for: album,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.forceRefreshUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .artist(let artist):
                        UnifiedReviewView.create(
                            for: artist,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.forceRefreshUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                MediaDetailView(
                    mediaType: mediaType,
                    isOwner: true,
                    userFavorite: nil,
                    onDelete: {
                        // Handle delete based on media type
                        Task {
                            switch mediaType {
                            case .song(let song):
                                await viewModel.removeFavoriteSong(song)
                            case .album(let album):
                                await viewModel.removeFavoriteAlbum(album)
                            case .artist(let artist):
                                await viewModel.removeFavoriteArtist(artist)
                            }
                            showMediaDetail = false
                        }
                    }
                )
            }
        }
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
        // Present ReviewDetailView full screen for selected review
        .fullScreenCover(item: $selectedReviewForDetail) { review in
            NavigationView {
                ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
                    .environmentObject(authViewModel)
            }
        }
    }
    
    private func handleReviewTap(_ review: UserFavorite) {
        // Navigate directly to ReviewDetailView
        selectedReviewForDetail = review
    }
    
    private func performSearch(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        Task {
            do {
                // Search for all content types concurrently
                async let songsTask = viewModel.searchSongs(query: query)
                async let albumsTask = viewModel.searchAlbums(query: query)
                async let artistsTask = viewModel.searchArtists(query: query)
                
                let (songs, albums, artists) = try await (songsTask, albumsTask, artistsTask)
                
                await MainActor.run {
                    var results: [ReviewCreationModal.SearchResult] = []
                    
                    // Add songs (limit to 4 for better balance)
                    results.append(contentsOf: songs.prefix(4).map { ReviewCreationModal.SearchResult.song($0) })
                    
                    // Add albums (limit to 4 for better balance)
                    results.append(contentsOf: albums.prefix(4).map { ReviewCreationModal.SearchResult.album($0) })
                    
                    // Add artists (limit to 2 to avoid overwhelming results)
                    results.append(contentsOf: artists.prefix(2).map { ReviewCreationModal.SearchResult.artist($0) })
                    
                    // Sort results by relevance (songs first, then albums, then artists)
                    self.searchResults = results.sorted { first, second in
                        let firstPriority = priority(for: first)
                        let secondPriority = priority(for: second)
                        return firstPriority < secondPriority
                    }
                }
            } catch {
                await MainActor.run {
                    self.searchResults = []
                }
            }
        }
    }
    
    // Helper function to determine search result priority for sorting
    private func priority(for result: ReviewCreationModal.SearchResult) -> Int {
        switch result {
        case .song: return 1      // Songs get highest priority
        case .album: return 2     // Albums get medium priority
        case .artist: return 3    // Artists get lowest priority
        }
    }
    
    private func deleteReview(_ review: UserFavorite) async {
        do {
            switch review.itemType {
            case "song":
                if let song = review.toSong() {
                    await viewModel.removeFavoriteSong(song)
                }
            case "album":
                if let album = review.toAlbum() {
                    await viewModel.removeFavoriteAlbum(album)
                }
            case "artist":
                if let artistName = review.title {
                    await viewModel.removeFavoriteArtist(artistName)
                }
            default:
                break
            }
            
            // Refresh the user favorites after deletion
            await viewModel.fetchUserFavorites()
        } catch {
        }
    }
}

struct ReviewGridCard: View {
    let review: UserFavorite
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // State for artist artwork
    @State private var artistArtworkUrl: String = ""
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artworkSection
            contentSection
        }
        // Ensure square tiles with full-bleed artwork
        .aspectRatio(1, contentMode: .fit)
        .clipped()
    }
    
    private var artworkSection: some View {
        return ZStack(alignment: .topTrailing) {
            // Main artwork with proper handling for different item types
            Group {
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        ArtworkView(item: .song(song))
                            .aspectRatio(1, contentMode: .fill)
                            .clipped()
                    } else {
                        placeholderView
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
                            .aspectRatio(1, contentMode: .fill)
                            .clipped()
                    } else {
                        placeholderView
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
                        .aspectRatio(1, contentMode: .fill)
                        .clipped()
                default:
                    placeholderView
                }
            }
            
            // Star rating in top-right corner - pill-shaped badge
            if let rating = review.rating, rating > 0 {
                HStack(spacing: 3) {
                    Text(formatRating(rating))
                        .appTextStyle(.footnote)
                        .foregroundColor(.white)
                    Image(systemName: "star.fill")
                        .appTextStyle(.footnote)
                        .foregroundColor(Color(hex: "#FFD700"))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.15))
                        .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
                )
                .padding(.top, 8)
                .padding(.trailing, 8)
            }
        }
    }
    
    private var placeholderView: some View {
        Rectangle()
            .fill(Color(.systemGray5))
            .aspectRatio(1, contentMode: .fill)
            .overlay(
                Image(systemName: getPlaceholderIcon())
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
            )
    }
    
    private func getPlaceholderIcon() -> String {
        switch review.itemType {
        case "song":
            return "music.note"
        case "album":
            return "rectangle.stack"
        case "artist":
            return "person.circle"
        default:
            return "music.note"
        }
    }
    
    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            
            // Title and Artist at bottom - enhanced text visibility
            VStack(alignment: .leading, spacing: 2) {
                Text(contentTitle)
                    .appTextStyle(.caption)
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                        .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                        .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
    }
    
    private var contentTitle: String {
        review.title ?? "Unknown"
    }
    
    private var contentSubtitle: String? {
        switch review.itemType {
        case "song":
            return review.artist ?? "Unknown Artist"
        case "album":
            return review.artist ?? "Unknown Artist"
        case "artist":
            return nil // Don't show subtitle for artists to avoid duplication
        default:
            return review.artist
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

struct EmptyReviewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.circle")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Reviews Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Start reviewing your favorite music to see them here")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Review Card Component
struct ReviewCard: View {
    let review: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                // Album Art
                let albumArtUrl = extractAlbumArtUrlFromMetadata(review.itemMetadata, itemType: review.itemType)
                AsyncImage(url: URL(string: albumArtUrl ?? "")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(hex: "#F2F2F7"))
                        .overlay(
                            Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                                .font(.system(size: 24))
                                .foregroundColor(Color(hex: "#8E8E93"))
                        )
                }
                .frame(width: .infinity, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Title and Artist
                VStack(alignment: .leading, spacing: 0) {
                    Text(review.title ?? "Unknown")
                        .appTextStyle(.body)
                        .foregroundColor(Color(hex: "#007AFF"))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    Text(review.artist ?? "Unknown Artist")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    // Type indicator
                    HStack {
                        Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                            .appTextStyle(.caption)
                            .foregroundColor(Color(hex: "#007AFF"))
                        Text(review.itemType == "song" ? "Song" : "Album")
                            .appTextStyle(.caption)
                            .foregroundColor(Color(hex: "#007AFF"))
                        Spacer()
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Profile Search Result Row
struct ProfileSearchResultRow: View {
    let result: ReviewCreationModal.SearchResult
    let isSelected: Bool
    let onTap: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: {
            isPressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                onTap()
                isPressed = false
            }
        }) {
            HStack(spacing: 12) {
                // Artwork (simplified without type badge)
                AsyncImage(url: URL(string: result.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: iconName)
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 50, height: 50)
                .cornerRadius(8)
                
                // Content info with clean layout
                VStack(alignment: .leading, spacing: 4) {
                    // Title
                    Text(result.title)
                        .appTextStyle(.body)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    // Subtitle (artist/album name)
                    Text(result.subtitle)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    // Media type label below
                    Text(mediaTypeLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.blue)
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Selection indicator
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 20))
                        .foregroundColor(.blue)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.green.opacity(0.1) : Color(.systemGray6))
            )
            .contentShape(Rectangle())
        }
        .scaleEffect(isPressed ? 0.95 : 1.0)
        .animation(.easeInOut(duration: 0.1), value: isPressed)
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - Computed Properties
    
    private var iconName: String {
        switch result {
        case .song: return "music.note"
        case .album: return "opticaldisc"
        case .artist: return "person.fill"
        }
    }
    
    private var mediaTypeLabel: String {
        switch result {
        case .song: return "Song"
        case .album: return "Album"
        case .artist: return "Artist"
        }
    }
}

// MARK: - Local Helpers (metadata parsing)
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

private func extractAlbumArtUrlFromMetadata(_ metadata: String?, itemType: String) -> String? {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return nil
    }
    
    if itemType == "song" {
        return json["albumArtUrl"] as? String
    } else if itemType == "album" {
        return json["albumArtUrl"] as? String ?? json["artworkUrl"] as? String
    }
    return nil
}


