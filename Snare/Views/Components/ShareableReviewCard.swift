import SwiftUI
import Kingfisher

/// A review card specifically designed for sharing - optimized for image export
/// with proper branding, contrast, and readability
struct ShareableReviewCard: View {
    let favorite: UserFavorite
    let profile: Profile?
    let cardSize: CGSize
    let preloadedArtwork: UIImage?
    
    // Default to Instagram story size (1080x1920) but allow customization
    init(favorite: UserFavorite, profile: Profile?, cardSize: CGSize = CGSize(width: 1080, height: 1920), preloadedArtwork: UIImage? = nil) {
        self.favorite = favorite
        self.profile = profile
        self.cardSize = cardSize
        self.preloadedArtwork = preloadedArtwork
    }
    
    @State private var artistArtworkUrl: String = ""
    
    private var title: String {
        favorite.title ?? "Unknown"
    }
    
    private var subtitle: String {
        favorite.artist ?? ""
    }
    
    // Header sizing tuned to card width
    private var headerAvatarSize: CGFloat {
        return min(cardSize.width * 0.075, 80)
    }
    private var headerNameFontSize: CGFloat {
        return max(17, cardSize.width * 0.040)
    }
    private var headerSubtextFontSize: CGFloat {
        return max(13, cardSize.width * 0.03)
    }
    
    // Branding sizing (set intentionally large to verify edits)
    private var brandingLogoHeight: CGFloat {
        return max(56, cardSize.width * 0.10) // MASSIVE for verification
    }
    private var brandingTitleFontSize: CGFloat {
        return max(32, cardSize.width * 0.06) // MASSIVE for verification
    }
    private var brandingTaglineFontSize: CGFloat {
        return max(18, cardSize.width * 0.035)
    }
    
    var body: some View {
        ZStack {
            // Background gradient for better contrast
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.black.opacity(0.8),
                    Color.black.opacity(0.6),
                    Color.black.opacity(0.8)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            VStack(spacing: 0) {
                // Top spacer
                Spacer()
                
                // Main content
                VStack(spacing: 32) {
                    // Styled header above artwork
                    HStack {
                        Text("check out my review on snare")
                            .font(.system(size: max(16, cardSize.width * 0.04), weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 40)
                    .padding(.bottom, 12)
                    
                    // Album artwork - larger for sharing
                    ZStack(alignment: .topTrailing) {
                        // Artwork
                        if let preloadedArtwork {
                            Image(uiImage: preloadedArtwork)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: min(cardSize.width * 0.62, 800), height: min(cardSize.width * 0.62, 800))
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
                        } else if favorite.itemType == "song", let song = favorite.toSong(), let url = song.artworkURL {
                            KFImage(url)
                                .placeholder { Color.gray.opacity(0.3) }
                                .fade(duration: 0.25)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: min(cardSize.width * 0.62, 800), height: min(cardSize.width * 0.62, 800))
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
                                .onAppear { print("[ShareCard][render] Using KFImage for song url=\(url.absoluteString)") }
                        } else if favorite.itemType == "album", let album = favorite.toAlbum(), let url = URL(string: album.artworkUrl) {
                            KFImage(url)
                                .placeholder { Color.gray.opacity(0.3) }
                                .fade(duration: 0.25)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: min(cardSize.width * 0.62, 800), height: min(cardSize.width * 0.62, 800))
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
                                .onAppear { print("[ShareCard][render] Using KFImage for album url=\(url.absoluteString)") }
                        } else if favorite.itemType == "artist" {
                            ArtistArtworkView(
                                artistName: favorite.artist ?? favorite.title ?? favorite.itemId,
                                artworkUrl: artistArtworkUrl.isEmpty ? nil : artistArtworkUrl
                            )
                            .aspectRatio(contentMode: .fill)
                            .frame(width: min(cardSize.width * 0.62, 800), height: min(cardSize.width * 0.62, 800))
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
                            .task {
                                if artistArtworkUrl.isEmpty {
                                    let url = await ArtistArtworkService.shared.getArtworkUrl(for: favorite.artist ?? favorite.title ?? favorite.itemId)
                                    if !url.isEmpty {
                                        artistArtworkUrl = url
                                    }
                                }
                            }
                        } else {
                            Color.gray.opacity(0.3)
                                .frame(width: min(cardSize.width * 0.62, 800), height: min(cardSize.width * 0.62, 800))
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
                        }
                        
                        // Removed overlay rating; moved rating display below artwork
                    }
                    
                    // Rating row (below artwork)
                    if let rating = favorite.rating, rating > 0 {
                        let starSize = max(20, cardSize.width * 0.05)
                        HStack(alignment: .center, spacing: starSize * 0.2) {
                            ForEach(0..<5, id: \.self) { index in
                                let sym: String = {
                                    let lower = Double(index)
                                    if rating >= lower + 1 { return "star.fill" }
                                    if rating >= lower + 0.5 { return "star.leadinghalf.filled" }
                                    return "star"
                                }()
                                Image(systemName: sym)
                                    .font(.system(size: starSize, weight: .medium))
                                    .foregroundColor(Color.yellow)
                                    .shadow(color: Color.black.opacity(0.4), radius: 2, x: 0, y: 1)
                            }
                        }
                        .padding(.top, 8)
                    }

                    // Title and artist
                    VStack(spacing: 8) {
                        Text(title)
                            .font(.system(size: max(22, cardSize.width * 0.055), weight: .bold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: max(16, cardSize.width * 0.032), weight: .semibold))
                                .foregroundColor(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 40)
                    
                    // Review text if available
                    if let reviewText = favorite.review, !reviewText.isEmpty {
                        Text(reviewText)
                            .font(.system(size: max(14, cardSize.width * 0.032), weight: .medium))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(5)
                            .padding(.horizontal, 40)
                            .padding(.vertical, 20)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.white.opacity(0.1))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16)
                                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                    )
                            )
                            .padding(.horizontal, 40)
                    }
                }
                
                Spacer()
                
                // Snare branding at bottom
                HStack(spacing: 8) {
                    Image("logo_bw")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: max(22, cardSize.width * 0.055))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    
                    Text("Snare Music")
                        .font(.system(size: max(22, cardSize.width * 0.055), weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                }
                .padding(.bottom, 30)
            }
        }
        .frame(width: cardSize.width, height: cardSize.height)
    }
    
    private func formatRating(_ rating: Double) -> String {
        let rounded = round(rating * 10) / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        } else {
            return String(format: "%.1f", rounded)
        }
    }
}

// MARK: - View to Image Renderer
extension View {
    @MainActor
    func asUIImage(size: CGSize) -> UIImage? {
        let controller = UIHostingController(rootView: self)
        controller.view.bounds = CGRect(origin: .zero, size: size)
        controller.view.backgroundColor = .clear
        
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }
    }
}

#Preview {
    let sampleReview = UserFavorite(
        id: UUID(),
        userId: "sample-user",
        itemType: "album",
        itemId: "sample-album",
        displayOrder: 0,
        createdAt: Date(),
        itemMetadata: nil,
        title: "The Dark Side of the Moon",
        artist: "Pink Floyd",
        album: "The Dark Side of the Moon",
        review: "An absolute masterpiece that changed my perspective on music forever. The way each track flows into the next creates an incredible journey.",
        rating: 4.8,
        user: nil,
        song: nil
    )
    
    let sampleProfile = Profile(
        id: "sample-id",
        username: "musiclover",
        display_name: "Music Lover",
        avatar_url: nil,
        bio: nil,
        created_at: ISO8601DateFormatter().string(from: Date()),
        theme_preference: nil,
        notification_settings: nil,
        privacy_settings: nil,
        website_links: nil,
        name: nil,
        provider: nil,
        password: nil,
        onboarding_completed: false,
        first_review_completed: false,
        is_active: true,
        tastemaker: false
    )
    
    ShareableReviewCard(
        favorite: sampleReview,
        profile: sampleProfile,
        cardSize: CGSize(width: 400, height: 600)
    )
    .previewLayout(.sizeThatFits)
}
