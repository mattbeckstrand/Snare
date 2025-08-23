import SwiftUI
import UIKit
import Kingfisher
import MessageUI

/// A comprehensive visual share experience that shows a preview of the shareable card
/// and provides multiple sharing options
struct VisualReviewShareSheet: View {
    let favorite: UserFavorite
    let profile: Profile?
    let onDismiss: () -> Void
    
    @State private var shareImage: UIImage?
    @State private var isGeneratingImage = false
    @State private var selectedCardSize: CardSize = .instagramStory
    @State private var showSystemShare = false
    @State private var showSavedToast = false
    @State private var linkCopied = false
    @State private var artworkSnapshot: UIImage?
    @State private var avatarSnapshot: UIImage?
    @State private var showMessageComposer = false
    
    enum CardSize: CaseIterable {
        case instagramStory
        case instagramPost  
        case twitterPost
        case custom
        
        var displayName: String {
            switch self {
            case .instagramStory: return "Instagram Story"
            case .instagramPost: return "Instagram Post"
            case .twitterPost: return "Twitter Post"
            case .custom: return "Custom"
            }
        }
        
        var size: CGSize {
            switch self {
            case .instagramStory: return CGSize(width: 1080, height: 1920)
            case .instagramPost: return CGSize(width: 1080, height: 1080)
            case .twitterPost: return CGSize(width: 1200, height: 675)
            case .custom: return CGSize(width: 800, height: 1000)
            }
        }
        
        var aspectRatio: CGFloat {
            return size.width / size.height
        }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header
                VStack(spacing: 16) {
                    Text("Share Your Review")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.primary)
                }
                .padding(.top, 20)
                .padding(.horizontal, 20)
                
                // Fixed card size (Instagram Story)
                Spacer(minLength: 8)
                
                // Card preview
                VStack(spacing: 16) {
                    Text("Preview")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(.systemGray6))
                            .aspectRatio(selectedCardSize.aspectRatio, contentMode: .fit)
                        
                        if isGeneratingImage {
                            ProgressView("Generating preview...")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        } else if let shareImage = shareImage {
                            Image(uiImage: shareImage)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .cornerRadius(16)
                        } else {
                            VStack(spacing: 12) {
                                Image(systemName: "photo")
                                    .font(.system(size: 40))
                                    .foregroundColor(.secondary)
                                Text("Tap to generate preview")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .frame(maxHeight: 300)
                    .padding(.horizontal, 20)
                    .onTapGesture {
                        if shareImage == nil {
                            generateShareImage()
                        }
                    }
                }
                .padding(.top, 24)
                
                Spacer()
                
                // Actions (Save + Messages + Copy Link)
                VStack(spacing: 12) {
                    if shareImage != nil {
                        Button(action: saveImageToPhotos) {
                            HStack {
                                Image(systemName: "square.and.arrow.down")
                                    .font(.system(size: 16, weight: .medium))
                                Text("Save Image to Photos")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .foregroundColor(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(.systemGray5))
                            )
                        }
                        .padding(.horizontal, 20)
                        
                        if MFMessageComposeViewController.canSendText() {
                            Button(action: { showMessageComposer = true }) {
                                HStack {
                                    Image(systemName: "message.fill")
                                        .font(.system(size: 16, weight: .medium))
                                    Text("Send in Messages")
                                        .font(.system(size: 16, weight: .semibold))
                                }
                                .foregroundColor(.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color(.systemGray5))
                                )
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    
                    Button(action: copyLink) {
                        HStack {
                            Image(systemName: "link")
                                .font(.system(size: 16, weight: .medium))
                            Text("Copy Link")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 28)
            }
            .overlay(alignment: .bottom) {
                if showSavedToast {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                        Text("Saved to Photos").font(.system(size: 14, weight: .semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemBackground))
                            .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 4)
                    )
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    onDismiss()
                }
            )
        }
        .sheet(isPresented: $showMessageComposer) {
            let body = generateShareText() + " " + "https://snaremusic.app/review/\(favorite.id)"
            let data = shareImage?.jpegData(compressionQuality: 0.9)
            MessageComposeView(body: body, imageData: data)
        }
        .onAppear {
            prefetchArtwork()
            prefetchAvatar()
            generateShareImage()
        }
        .onChange(of: artworkSnapshot) { _ in
            // Regenerate when artwork arrives so preview updates
            generateShareImage()
        }
        .onChange(of: avatarSnapshot) { _ in
            // Regenerate when avatar arrives so preview updates
            generateShareImage()
        }
    }
    
    private func generateShareImage() {
        isGeneratingImage = true
        
        Task {
            let cardView = ShareableReviewCard(
                favorite: favorite,
                profile: profile,
                cardSize: selectedCardSize.size,
                preloadedArtwork: artworkSnapshot,
                preloadedAvatar: avatarSnapshot
            )
            
            let image = await cardView.asUIImage(size: selectedCardSize.size)
            
            await MainActor.run {
                shareImage = image
                isGeneratingImage = false
            }
        }
    }
    
    private func copyLink() {
        let appLink = "https://snaremusic.app/review/\(favorite.id)"
        UIPasteboard.general.string = appLink
        linkCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { linkCopied = false }
    }
    
    private func prefetchArtwork() {
        if let song = favorite.toSong(), let url = song.artworkURL {
            Task {
                if let data = try? await URLSession.shared.data(from: url).0,
                   let image = UIImage(data: data) {
                    await MainActor.run { artworkSnapshot = image }
                }
            }
        } else if favorite.itemType == "album", let album = favorite.toAlbum(), let url = URL(string: album.artworkUrl) {
            Task {
                if let data = try? await URLSession.shared.data(from: url).0,
                   let image = UIImage(data: data) {
                    await MainActor.run { artworkSnapshot = image }
                }
            }
        } else if favorite.itemType == "artist" {
            Task {
                let artistName = favorite.artist ?? favorite.title ?? favorite.itemId
                let urlString = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
                guard !urlString.isEmpty else { return }

                if urlString.hasPrefix("data:image/svg+xml;base64,") {
                    // Use Kingfisher to decode data-URI SVG consistently with ArtistArtworkView
                    if let url = URL(string: urlString) {
                        do {
                            let image = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UIImage, Error>) in
                                KingfisherManager.shared.retrieveImage(with: url) { result in
                                    switch result {
                                    case .success(let r): continuation.resume(returning: r.image)
                                    case .failure(let e): continuation.resume(throwing: e)
                                    }
                                }
                            }
                            await MainActor.run { artworkSnapshot = image }
                        } catch {
                    
                        }
                    }
                } else if let url = URL(string: urlString) {
                    do {
                        let (data, _) = try await URLSession.shared.data(from: url)
                        if let image = UIImage(data: data) {
                            print("[ShareCard][prefetch] Fetched artist artwork bytes=\(data.count)")
                            await MainActor.run { artworkSnapshot = image }
                        }
                    } catch {
                        print("[ShareCard][prefetch][artist] Network fetch failed: \(error)")
                    }
                }
            }
        }
    }
    
    private func prefetchAvatar() {
        guard let urlString = profile?.avatar_url, let url = URL(string: urlString) else { return }
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let image = UIImage(data: data) {
                    await MainActor.run { avatarSnapshot = image }
                }
            } catch {
                // Ignore; fall back to placeholder
            }
        }
    }
    
    private func saveImageToPhotos() {
        guard let image = shareImage else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { showSavedToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeInOut(duration: 0.25)) { showSavedToast = false }
        }
    }
    
    private func generateShareText() -> String {
        switch favorite.itemType {
        case "artist":
            let artistName = favorite.artist ?? favorite.title ?? "Unknown Artist"
            return "Check out my review of \(artistName) on Snare"
            
        case "album":
            let albumName = favorite.album ?? favorite.title ?? "Unknown Album"
            return "Check out my review of \(albumName) on Snare"
            
        case "song":
            let songName = favorite.title ?? "Unknown Song"
            return "Check out my review of \(songName) on Snare"
            
        default:
            let title = favorite.title ?? "Unknown"
            return "Check out my review of \(title) on Snare"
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
}

// MARK: - MessageComposeView (UIKit wrapper)
struct MessageComposeView: UIViewControllerRepresentable {
    let body: String
    let imageData: Data?
    
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.messageComposeDelegate = context.coordinator
        vc.body = body
        if let imageData, let image = UIImage(data: imageData) {
            vc.addAttachmentData(image.jpegData(compressionQuality: 0.9) ?? imageData, typeIdentifier: "public.jpeg", filename: "snare-review.jpg")
        }
        return vc
    }
    
    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator { Coordinator() }
    
    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            controller.dismiss(animated: true)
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
        title: "Abbey Road",
        artist: "The Beatles",
        album: "Abbey Road",
        review: "A timeless masterpiece that showcases the Beatles at their creative peak.",
        rating: 5.0,
        user: nil,
        song: nil
    )
    
    let sampleProfile = Profile(
        id: "sample-id",
        username: "beatlesfan",
        display_name: "Beatles Fan",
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
    
    VisualReviewShareSheet(
        favorite: sampleReview,
        profile: sampleProfile,
        onDismiss: {}
    )
}
