import SwiftUI
import UIKit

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
                                        await generateAndShareToMessages()
                                    }
                                }
                            )
                            
                            ShareOptionView(
                                systemIcon: "square.and.arrow.up",
                                label: "More",
                                color: .blue,
                                plain: true,
                                action: {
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
    
    private func generateAndShareToMessages() async {
        print("[NativeShareSheet] Generating share image for Messages")
        let image = await generateShareImage()
        await MainActor.run {
            self.shareImage = image
            self.showSystemShare = true
        }
    }
    
    private func generateShareImage() async -> UIImage? {
        await ShareableReviewCard(
            favorite: favorite,
            profile: profile,
            cardSize: CGSize(width: 1080, height: 1920),
            preloadedArtwork: nil,
            preloadedAvatar: nil
        ).asUIImage(size: CGSize(width: 1080, height: 1920))
    }
    
    private func shareToInstagram() async {
        print("[NativeShareSheet] Sharing to Instagram")
        guard let image = await generateShareImage() else {
            print("[NativeShareSheet] Failed to generate image for Instagram share")
            return
        }
        
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        let jpeg = image.jpegData(compressionQuality: 0.9)
        let link = URL(string: "https://snaremusic.app/review/\(favorite.id.uuidString)")
        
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
        if let appId = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String, !appId.isEmpty {
            item["com.instagram.sharedSticker.appID"] = appId
        }
        
        UIPasteboard.general.setItems([item], options: [.expirationDate: Date().addingTimeInterval(60)])
        
        if var comps = URLComponents(string: "instagram-stories://share") {
            if !bundleId.isEmpty { 
                comps.queryItems = [URLQueryItem(name: "source_application", value: bundleId)] 
            }
            if let url = comps.url {
                let opened = await UIApplication.shared.open(url, options: [:])
                if !opened {
                    print("[NativeShareSheet] Instagram not installed")
                    await MainActor.run {
                        showSystemShare = true
                    }
                }
                return
            }
        }
        
        await MainActor.run {
            showSystemShare = true
        }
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


