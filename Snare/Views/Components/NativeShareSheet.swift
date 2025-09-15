import SwiftUI
import UIKit
import Kingfisher

/// A native iOS-style share sheet that shows recently messaged people at the top
/// and standard share options at the bottom, similar to the native iOS share experience
struct NativeShareSheet: View {
    let favorite: UserFavorite
    let profile: Profile?
    let onDismiss: () -> Void
    let onShareToDMs: (Profile) -> Void
    
    @State private var recentlyMessaged: [Profile] = []
    @State private var isLoadingRecents = true
    @State private var showSystemShare = false
    @State private var shareImage: UIImage?
    @State private var artworkSnapshot: UIImage?
    @State private var avatarSnapshot: UIImage?
    @State private var showMessageComposer = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Handle/drag indicator
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(.systemGray4))
                .frame(width: 36, height: 5)
                .padding(.top, 8)
                .padding(.bottom, 20)
            
            ScrollView {
                VStack(spacing: 24) {
                    // Recently messaged people section
                    if !recentlyMessaged.isEmpty {
                        VStack(spacing: 16) {
                            HStack {
                                Text("Recently messaged")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 20)
                            
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(recentlyMessaged, id: \.id) { person in
                                        RecentContactView(
                                            profile: person,
                                            onTap: {
                                                // Analytics: Song shared via DM
                                                Analytics.shared.capture(.songShared, properties: [
                                                    "share_method": "dm",
                                                    "song_id": favorite.itemId,
                                                    "item_type": favorite.itemType,
                                                    "recipient_id": person.id
                                                ])
                                                onShareToDMs(person)
                                                onDismiss()
                                            }
                                        )
                                        .frame(width: 70) // Fixed width for consistent spacing
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        }
                    }
                    
                    // Divider
                    if !recentlyMessaged.isEmpty {
                        Divider()
                            .padding(.horizontal, 20)
                    }
                    
                    // Standard share options
                    VStack(spacing: 16) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4), spacing: 16) {
                            ShareOptionView(
                                systemIcon: "message",
                                label: "Messages",
                                color: Color(red: 0.4, green: 0.8, blue: 0.4),
                                plain: true,
                                action: {
                                    Task {
                                        await prepareMessageShare()
                                    }
                                }
                            )
                            
                            ShareOptionView(
                                systemIcon: "square.and.arrow.up",
                                label: "More",
                                color: .blue,
                                plain: true,
                                action: {
                                    // Analytics: Song shared via system share
                                    Analytics.shared.capture(.songShared, properties: [
                                        "share_method": "system",
                                        "song_id": favorite.itemId,
                                        "item_type": favorite.itemType
                                    ])
                                    showSystemShare = true
                                }
                            )
                            
                            ShareOptionView(
                                systemIcon: "link",
                                label: "Copy Link",
                                color: .gray,
                                plain: true,
                                action: copyLink
                            )
                            
                            ShareOptionView(
                                systemIcon: "camera.fill",
                                assetName: "icon_instagram_reels",
                                label: "Instagram",
                                color: .purple,
                                plain: true,
                                action: {
                                    Task {
                                        await shareToInstagram()
                                    }
                                }
                            )
                        }
                        .padding(.horizontal, 20)
                    }
                    
                    // Add some bottom padding
                    Color.clear.frame(height: 20)
                }
            }
        }
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .onAppear {
            loadRecentlyMessaged()
        }
        .sheet(isPresented: $showSystemShare) {
            if let shareImage = shareImage {
                ShareSheet(
                    activityItems: [
                        "Check out this review on Snare",
                        shareImage,
                        URL(string: "https://snaremusic.app/review/\(favorite.id)")!
                    ]
                )
            } else {
                ShareSheet(
                    activityItems: [
                        "Check out this review on Snare",
                        URL(string: "https://snaremusic.app/review/\(favorite.id)")!
                    ]
                )
            }
        }
        .sheet(isPresented: $showMessageComposer) {
            let body = generateShareText() + " " + "https://snaremusic.app/review/\(favorite.id)"
            let data = shareImage?.jpegData(compressionQuality: 0.9)
            MessageComposeView(body: body, imageData: data)
        }
    }
    
    private func loadRecentlyMessaged() {
        Task {
            print("[NativeShareSheet] Loading recently messaged people")
            do {
                let recents = try await SupabaseService.shared.fetchRecentlyMessaged(limit: 8)
                await MainActor.run {
                    self.recentlyMessaged = recents
                    self.isLoadingRecents = false
                    print("[NativeShareSheet] Loaded \(recents.count) recent contacts")
                    for (index, contact) in recents.enumerated() {
                        print("[NativeShareSheet] Contact \(index): \(contact.displayName ?? contact.username ?? "Unknown") (id: \(contact.id.prefix(8)))")
                    }
                }
            } catch {
                print("[NativeShareSheet] Failed to load recent contacts: \(error)")
                await MainActor.run {
                    self.isLoadingRecents = false
                }
            }
        }
    }
    
    private func prepareMessageShare() async {
        print("[NativeShareSheet] Generating share image for Messages")
        async let art: UIImage? = prefetchArtwork()
        async let ava: UIImage? = prefetchAvatar()
        let (artwork, avatar) = await (art, ava)
        await MainActor.run {
            self.artworkSnapshot = artwork
            self.avatarSnapshot = avatar
        }
        let image = await generateShareImage()
        await MainActor.run {
            self.shareImage = image
            self.showMessageComposer = true
        }
    }
    
    private func generateShareImage() async -> UIImage? {
        await ShareableReviewCard(
            favorite: favorite,
            profile: profile,
            cardSize: CGSize(width: 1080, height: 1920),
            preloadedArtwork: artworkSnapshot,
            preloadedAvatar: avatarSnapshot
        ).asUIImage(size: CGSize(width: 1080, height: 1920))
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
    
    private func shareToInstagram() async {
        print("[NativeShareSheet] Sharing to Instagram")
        // Prefetch artwork/avatar to ensure images render inside exported card
        async let art: UIImage? = prefetchArtwork()
        async let ava: UIImage? = prefetchAvatar()
        let (artwork, avatar) = await (art, ava)
        await MainActor.run {
            self.artworkSnapshot = artwork
            self.avatarSnapshot = avatar
        }
        guard let image = await generateShareImage() else {
            print("[NativeShareSheet] Failed to generate image for Instagram share")
            return
        }
        
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        let jpeg = image.jpegData(compressionQuality: 0.9)
        let link = URL(string: "https://snaremusic.app/review/\(favorite.id.uuidString)")
        let jpegBytes = jpeg?.count ?? 0
        let hasAppId = ((Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String).map { !$0.isEmpty } ?? false)
        print("[NativeShareSheet] IG payload bytes=\(jpegBytes) link=\(link?.absoluteString ?? "nil") appIdPresent=\(hasAppId)")
        
        var item: [String: Any] = [
            "com.instagram.sharedSticker.backgroundTopColor": "#111111",
            "com.instagram.sharedSticker.backgroundBottomColor": "#000000"
        ]
        
        if let jpeg = jpeg { 
            item["com.instagram.sharedSticker.backgroundImage"] = jpeg 
        }
        if let link = link { 
            item["com.instagram.sharedSticker.contentURL"] = link.absoluteString 
        }
        let infoPlistAppId = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String
        let resolvedAppId = (infoPlistAppId?.isEmpty == false) ? infoPlistAppId! : "4085067598477084"
        if !resolvedAppId.isEmpty {
            print("[NativeShareSheet] Using FacebookAppID=\(resolvedAppId == infoPlistAppId ? resolvedAppId : "<fallback>")")
            item["com.instagram.sharedSticker.appID"] = resolvedAppId
        }
        
        print("[NativeShareSheet] Setting pasteboard with expiration 300s")
        UIPasteboard.general.setItems([item], options: [.expirationDate: Date().addingTimeInterval(300)])
        
        // Try multiple URL schemes for better reliability (with canOpenURL checks)
        // 1) instagram-stories://share (preferred for stickers)
        if var comps = URLComponents(string: "instagram-stories://share") {
            if !bundleId.isEmpty { comps.queryItems = [URLQueryItem(name: "source_application", value: bundleId)] }
            if let url = comps.url {
                let canOpen = UIApplication.shared.canOpenURL(url)
                print("[NativeShareSheet] canOpen instagram-stories://share -> \(canOpen)")
                if canOpen {
                    let opened = await UIApplication.shared.open(url, options: [:])
                    print("[NativeShareSheet] open instagram-stories://share opened=\(opened)")
                    if opened { return }
                }
            }
        }
        // 2) instagram://story-camera (fallback)
        if let url = URL(string: "instagram://story-camera") {
            let canOpen = UIApplication.shared.canOpenURL(url)
            print("[NativeShareSheet] canOpen instagram://story-camera -> \(canOpen)")
            if canOpen {
                let opened = await UIApplication.shared.open(url, options: [:])
                print("[NativeShareSheet] open instagram://story-camera opened=\(opened)")
                if opened { return }
            }
        }
        // 3) instagram://app (last resort)
        if let url = URL(string: "instagram://app") {
            let canOpen = UIApplication.shared.canOpenURL(url)
            print("[NativeShareSheet] canOpen instagram://app -> \(canOpen)")
            if canOpen {
                let opened = await UIApplication.shared.open(url, options: [:])
                print("[NativeShareSheet] open instagram://app opened=\(opened)")
                if opened { return }
            }
        }
        // 4) Offer to install Instagram via App Store if unavailable
        if let storeUrl = URL(string: "itms-apps://itunes.apple.com/app/instagram/id389801252") {
            let canOpen = UIApplication.shared.canOpenURL(storeUrl)
            print("[NativeShareSheet] canOpen App Store -> \(canOpen)")
            if canOpen {
                print("[NativeShareSheet] Opening App Store fallback for Instagram")
                _ = await UIApplication.shared.open(storeUrl, options: [:])
                return
            }
        }
        // If all else fails, show the system share sheet
        print("[NativeShareSheet] All IG schemes failed, showing system share sheet")
        await MainActor.run { showSystemShare = true }
    }

    // MARK: - Prefetch helpers (reuse logic from VisualReviewShareSheet)
    private func prefetchArtwork() async -> UIImage? {
        // Song artwork via Song.artworkURL
        if favorite.itemType == "song", let song = favorite.toSong(), let url = song.artworkURL {
            do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
        }
        // Album artwork via URL string
        if favorite.itemType == "album", let album = favorite.toAlbum(), let url = URL(string: album.artworkUrl) {
            do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
        }
        // Artist artwork via service (supports data-URI SVG via Kingfisher)
        if favorite.itemType == "artist" {
            let artistName = favorite.artist ?? favorite.title ?? favorite.itemId
            let urlString = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
            guard !urlString.isEmpty else { return nil }
            if urlString.hasPrefix("data:image/svg+xml;base64,") {
                if let url = URL(string: urlString) {
                    do {
                        let image = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UIImage, Error>) in
                            KingfisherManager.shared.retrieveImage(with: url) { result in
                                switch result { case .success(let r): continuation.resume(returning: r.image); case .failure(let e): continuation.resume(throwing: e) }
                            }
                        }
                        return image
                    } catch { return nil }
                }
            } else if let url = URL(string: urlString) {
                do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
            }
        }
        return nil
    }

    private func prefetchAvatar() async -> UIImage? {
        guard let urlString = profile?.avatar_url, let url = URL(string: urlString) else { return nil }
        do { let (data, _) = try await URLSession.shared.data(from: url); return UIImage(data: data) } catch { return nil }
    }
    
    private func copyLink() {
        let appLink = "https://snaremusic.app/review/\(favorite.id)"
        UIPasteboard.general.string = appLink
        print("[NativeShareSheet] Copied link to clipboard")
        
        // Show a brief feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
    }
}

// MARK: - Recent Contact View
struct RecentContactView: View {
    let profile: Profile
    let onTap: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            Button(action: onTap) {
                ProfileAvatar(
                    avatarUrl: profile.avatar_url,
                    size: 60,
                    userId: profile.id
                )
                .overlay(
                    Circle()
                        .stroke(Color(.systemGray5), lineWidth: 1)
                )
            }
            .buttonStyle(PlainButtonStyle())
            
            Text(profile.displayName ?? profile.username ?? "Unknown")
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(1)
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
                .foregroundColor(.primary)
                .frame(maxWidth: 70) // Match the frame width from HomeView carousel
        }
        .frame(width: 70) // Match the frame width from HomeView carousel
        .onAppear {
            print("[RecentContactView] Displaying profile: \(profile.displayName ?? profile.username ?? "Unknown") (id: \(profile.id.prefix(8))) avatar: \(profile.avatar_url ?? "nil")")
        }
    }
}

// MARK: - Share Option View
struct ShareOptionView: View {
    // Provide either an SF Symbol via systemIcon, or an asset via assetName
    var systemIcon: String? = nil
    var assetName: String? = nil
    let label: String
    let color: Color
    var plain: Bool = false
    var outlined: Bool = false
    let action: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                ZStack {
                    if !plain {
                        if outlined {
                            Circle()
                                .stroke(color, lineWidth: 2)
                                .background(Circle().fill(Color.clear))
                        } else {
                            Circle()
                                .fill(color)
                        }
                    }
                    Group {
                        if let assetName = assetName, UIImage(named: assetName) != nil {
                            Image(assetName)
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFit()
                                .padding(plain ? 6 : 14)
                        } else if let systemIcon = systemIcon {
                            Image(systemName: systemIcon)
                                .font(plain ? .title : .title2)
                                .fontWeight(.medium)
                                .foregroundColor(plain ? color : (outlined ? color : .white))
                        }
                    }
                }
                .frame(width: 60, height: 60)
            }
            .buttonStyle(PlainButtonStyle())
            
            Text(label)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - System Share Sheet Wrapper
struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: nil
        )
        return controller
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}


