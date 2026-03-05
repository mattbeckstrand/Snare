import SwiftUI

struct UserUnifiedReviewsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedReviewForDetail: UserFavorite? = nil
    
    private var combinedReviews: [UserFavorite] {
        return viewModel.userFavorites
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if combinedReviews.isEmpty {
                UserEmptyReviewsView()
            } else {
                // Grid Layout for Reviews (3 columns Instagram style)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0)
                ], spacing: 0) {
                    ForEach(combinedReviews) { review in
                        UserReviewGridCard(review: review)
                            .environmentObject(authViewModel)
                            .onTapGesture {
                                handleReviewTap(review)
                            }
                    }
                }
            }
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                MediaDetailView(
                    mediaType: mediaType,
                    isOwner: false,
                    userFavorite: nil,
                    onDelete: {
                        // Not applicable for other users' profiles
                    }
                )
            }
        }
        .background(
            NavigationLink(
                destination: Group {
                    if let song = selectedSongForDetail {
                        NewSongDetailView(song: song)
                            .environmentObject(authViewModel)
                    } else {
                        EmptyView()
                    }
                },
                isActive: Binding(
                    get: { selectedSongForDetail != nil },
                    set: { if !$0 { selectedSongForDetail = nil } }
                )
            ) {
                EmptyView()
            }
            .hidden()
        )
        .fullScreenCover(item: $selectedReviewForDetail) { review in
            NavigationStack {
                ReviewDetailView(favorite: review, profile: review.user, targetCommentId: nil)
                    .environmentObject(authViewModel)
            }
        }
    }
    
    private func handleReviewTap(_ review: UserFavorite) {
        // Navigate directly to ReviewDetailView
        selectedReviewForDetail = review
    }
}

struct UserEmptyReviewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.circle")
                .appTextStyle(.display)
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Reviews Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("This user hasn't reviewed any music yet")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

struct UserReviewGridCard: View {
    let review: UserFavorite
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // State for artist artwork
    @State private var artistArtworkUrl: String = ""
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artworkSection
            contentSection
        }
        // Force square card and full-bleed image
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
                        .fill(Color.black.opacity(0.5))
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
    
    private func extractArtworkUrlFromMetadata(_ metadata: String?) -> String {
        guard let metadataString = metadata,
              let metadataData = metadataString.data(using: .utf8),
              let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
            return ""
        }
        
        let possibleKeys = ["artworkUrl", "albumArtUrl", "artwork_url", "album_art_url", "imageUrl", "image_url"]
        
        for key in possibleKeys {
            if let url = metadata[key] as? String, !url.isEmpty {
                return url
            }
        }
        
        return ""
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
}
