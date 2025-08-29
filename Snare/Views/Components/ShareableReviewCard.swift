import SwiftUI
import Kingfisher

/// A review card specifically designed for sharing - optimized for image export
/// with proper branding, contrast, and readability
struct ShareableReviewCard: View {
    let favorite: UserFavorite
    let profile: Profile?
    let cardSize: CGSize
    let preloadedArtwork: UIImage?
    let preloadedAvatar: UIImage?
    
    // Default to Instagram story size (1080x1920) but allow customization
    init(favorite: UserFavorite, profile: Profile?, cardSize: CGSize = CGSize(width: 1080, height: 1920), preloadedArtwork: UIImage? = nil, preloadedAvatar: UIImage? = nil) {
        self.favorite = favorite
        self.profile = profile
        self.cardSize = cardSize
        self.preloadedArtwork = preloadedArtwork
        self.preloadedAvatar = preloadedAvatar
    }
    
    @State private var artistArtworkUrl: String = ""
    
    private var title: String {
        switch favorite.itemType {
        case "artist":
            return favorite.artist ?? favorite.title ?? "Unknown Artist"
        case "album":
            return favorite.album ?? favorite.title ?? "Unknown Album"
        case "song":
            return favorite.title ?? "Unknown Song"
        default:
            return favorite.title ?? "Unknown"
        }
    }
    
    private var subtitle: String {
        switch favorite.itemType {
        case "artist":
            return "" // No subtitle for artists
        case "album":
            return favorite.artist ?? ""
        case "song":
            let album = favorite.album ?? ""
            let artist = favorite.artist ?? ""
            if !album.isEmpty && !artist.isEmpty {
                return "\(album) • \(artist)"
            } else if !artist.isEmpty {
                return artist
            } else if !album.isEmpty {
                return album
            } else {
                return ""
            }
        default:
            return favorite.artist ?? ""
        }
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
            // Enhanced background with more sophisticated gradient
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: Color.black.opacity(0.95), location: 0.0),
                    .init(color: Color.black.opacity(0.7), location: 0.3),
                    .init(color: Color.black.opacity(0.8), location: 0.7),
                    .init(color: Color.black.opacity(0.95), location: 1.0)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            VStack(spacing: 0) {
                // User header section at top
                userHeaderSection
                    .padding(.top, max(40, cardSize.height * 0.05))
                    .padding(.horizontal, 40)
                
                Spacer()
                
                // Main content
                VStack(spacing: 28) {
                    
                    // Album artwork - enhanced with better styling
                    ZStack(alignment: .topTrailing) {
                        // Artwork with enhanced styling
                        if let preloadedArtwork {
                            Image(uiImage: preloadedArtwork)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: min(cardSize.width * 0.65, 800), height: min(cardSize.width * 0.65, 800))
                                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                )
                                .shadow(color: Color.black.opacity(0.6), radius: 25, x: 0, y: 15)
                        } else if favorite.itemType == "song", let song = favorite.toSong() {
                            MusicArtworkView(song: song)
                                .frame(width: min(cardSize.width * 0.65, 800), height: min(cardSize.width * 0.65, 800))
                                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                )
                                .shadow(color: Color.black.opacity(0.6), radius: 25, x: 0, y: 15)
                        } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                            AlbumArtworkView(
                                albumName: album.title,
                                artistName: album.artist,
                                artworkUrl: album.artworkUrl
                            )
                            .frame(width: min(cardSize.width * 0.65, 800), height: min(cardSize.width * 0.65, 800))
                            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.6), radius: 25, x: 0, y: 15)
                        } else if favorite.itemType == "artist" {
                            ArtistArtworkView(
                                artistName: favorite.artist ?? favorite.title ?? favorite.itemId,
                                artworkUrl: artistArtworkUrl.isEmpty ? nil : artistArtworkUrl
                            )
                            .aspectRatio(contentMode: .fill)
                            .frame(width: min(cardSize.width * 0.65, 800), height: min(cardSize.width * 0.65, 800))
                            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.6), radius: 25, x: 0, y: 15)
                            .task {
                                if artistArtworkUrl.isEmpty {
                                    let url = await ArtistArtworkService.shared.getArtworkUrl(for: favorite.artist ?? favorite.title ?? favorite.itemId)
                                    if !url.isEmpty {
                                        artistArtworkUrl = url
                                    }
                                }
                            }
                        } else {
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .fill(Color.gray.opacity(0.3))
                                .overlay(
                                    Image(systemName: "music.quarternote.3")
                                        .font(.system(size: min(cardSize.width * 0.1, 80)))
                                        .foregroundColor(.white.opacity(0.4))
                                )
                                .frame(width: min(cardSize.width * 0.65, 800), height: min(cardSize.width * 0.65, 800))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                )
                                .shadow(color: Color.black.opacity(0.6), radius: 25, x: 0, y: 15)
                        }
                        
                        // Removed overlay rating; moved rating display below artwork
                    }
                    
                    // Enhanced rating display (stars only)
                    if let rating = favorite.rating, rating > 0 {
                        let starSize = max(22, cardSize.width * 0.045)
                        HStack(alignment: .center, spacing: starSize * 0.15) {
                            ForEach(0..<5, id: \.self) { index in
                                let sym: String = {
                                    let lower = Double(index)
                                    if rating >= lower + 1 { return "star.fill" }
                                    if rating >= lower + 0.5 { return "star.leadinghalf.filled" }
                                    return "star"
                                }()
                                Image(systemName: sym)
                                    .font(.system(size: starSize, weight: .semibold))
                                    .foregroundColor(Color.yellow.opacity(0.95))
                                    .shadow(color: Color.black.opacity(0.5), radius: 3, x: 0, y: 2)
                            }
                        }
                        .padding(.vertical, 8)
                    }

                    // Enhanced title and subtitle section
                    VStack(spacing: 10) {
                        Text(title)
                            .font(.system(size: max(24, cardSize.width * 0.055), weight: .bold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .shadow(color: Color.black.opacity(0.3), radius: 2, x: 0, y: 1)
                        
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: max(16, cardSize.width * 0.035), weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .tracking(0.3)
                        }
                    }
                    .padding(.horizontal, 40)
                    
                    // Enhanced review text display
                    if let reviewText = favorite.review, !reviewText.isEmpty {
                        VStack(spacing: 12) {
                            // Quote indicator
                            Image(systemName: "quote.opening")
                                .font(.system(size: max(16, cardSize.width * 0.035), weight: .medium))
                                .foregroundColor(.white.opacity(0.6))
                            
                            Text(reviewText)
                                .font(.system(size: max(15, cardSize.width * 0.032), weight: .medium))
                                .foregroundColor(.white.opacity(0.95))
                                .multilineTextAlignment(.center)
                                .lineLimit(6)
                                .lineSpacing(2)
                                .italic()
                        }
                        .padding(.horizontal, 40)
                    }
                }
                
                Spacer()
                
                // Enhanced Snare branding at bottom
                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        Image("logo_bw")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(height: max(28, cardSize.width * 0.055))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        
                        Text("Snare")
                            .font(.system(size: max(28, cardSize.width * 0.065), weight: .bold, design: .serif))
                            .foregroundColor(.white.opacity(0.95))
                    }
                    
                    Text(shareAttributionText())
                        .font(.system(size: max(14, cardSize.width * 0.032), weight: .medium))
                        .foregroundColor(.white.opacity(0.8))
                        .tracking(0.3)
                }
                .padding(.bottom, max(35, cardSize.height * 0.04))
            }
        }
        .frame(width: cardSize.width, height: cardSize.height)
    }
    
    // MARK: - User Header Section
    private var userHeaderSection: some View {
        HStack(spacing: 12) {
            // User avatar
            if let preloadedAvatar {
                Image(uiImage: preloadedAvatar)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: headerAvatarSize, height: headerAvatarSize)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 2)
                    )
                    .shadow(color: Color.black.opacity(0.3), radius: 8, x: 0, y: 4)
            } else if let profile = profile, let avatarUrl = profile.avatar_url, let url = URL(string: avatarUrl) {
                KFImage(url)
                    .placeholder { 
                        Circle()
                            .fill(Color.gray.opacity(0.3))
                            .overlay(
                                Image(systemName: "person.fill")
                                    .foregroundColor(.white.opacity(0.6))
                                    .font(.system(size: headerAvatarSize * 0.4))
                            )
                    }
                    .fade(duration: 0.25)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: headerAvatarSize, height: headerAvatarSize)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 2)
                    )
                    .shadow(color: Color.black.opacity(0.3), radius: 8, x: 0, y: 4)
            } else {
                // Default avatar
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.purple.opacity(0.8), Color.blue.opacity(0.8)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        Image(systemName: "person.fill")
                            .foregroundColor(.white)
                            .font(.system(size: headerAvatarSize * 0.4, weight: .medium))
                    )
                    .frame(width: headerAvatarSize, height: headerAvatarSize)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 2)
                    )
                    .shadow(color: Color.black.opacity(0.3), radius: 8, x: 0, y: 4)
            }
            
            // User info
            VStack(alignment: .leading, spacing: 4) {
                Text(profile?.display_name ?? profile?.username ?? "Music Lover")
                    .font(.system(size: headerNameFontSize, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                if let username = profile?.username, profile?.display_name != nil {
                    Text("@\(username)")
                        .font(.system(size: headerSubtextFontSize, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)
                }
            }
            
            Spacer()
        }
    }
    
    private func formatRating(_ rating: Double) -> String {
        let rounded = round(rating * 10) / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        } else {
            return String(format: "%.1f", rounded)
        }
    }
    
    private func shareAttributionText() -> String {
        let currentUserId = AuthService.shared.session?.user.id.uuidString.lowercased()
        let authorId = profile?.id.lowercased()
        let isMine = (currentUserId != nil && authorId != nil && currentUserId == authorId)
        if isMine {
            return "Check out my review on snare"
        }
        let name = profile?.display_name ?? profile?.username ?? "their"
        let possessive: String
        if name.lowercased().hasSuffix("s") {
            possessive = "\(name)’" // e.g., James’
        } else {
            possessive = "\(name)’s"
        }
        return "Check out \(possessive) review on snare"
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
        display_name: "Alex Thompson",
        avatar_url: "https://picsum.photos/200/200?random=1",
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
