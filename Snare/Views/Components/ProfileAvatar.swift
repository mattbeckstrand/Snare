import SwiftUI
import Kingfisher

struct ProfileAvatar: View {
    let avatarUrl: String?
    let size: CGFloat
    let borderWidth: CGFloat
    let borderColor: Color
    /// When true, tapping the avatar will open a full-screen preview.
    let enablePreview: Bool
    /// When true (and enablePreview is also true), the full-screen preview shows an Edit button that opens EditProfileView.
    let allowEdit: Bool
    /// When true, shows a blue circle indicator if the user has new music
    let showNewMusicIndicator: Bool
    /// The user ID to check for new music (required if showNewMusicIndicator is true)
    let userId: String?
    /// When true, shows a special indicator for the current user
    let isCurrentUser: Bool
    #if DEBUG
    /// Optional debug index (e.g., position in avatar carousel) for instrumentation
    let debugIndex: Int?
    /// Creation timestamp to measure time-to-first-image
    private let __creationTime = CFAbsoluteTimeGetCurrent()
    @State private var __debugHitType: String = "none"
    #endif
    
    @StateObject private var newMusicService = NewMusicIndicatorService.shared
    @State private var showFullScreenPreview = false
    @StateObject private var imageReloadManager = ImageReloadManager.shared

    #if DEBUG
    init(
        avatarUrl: String?, 
        size: CGFloat = 56,
        borderWidth: CGFloat = 0,
        borderColor: Color = .clear,
        enablePreview: Bool = false,
        allowEdit: Bool = false,
        showNewMusicIndicator: Bool = false,
        userId: String? = nil,
        isCurrentUser: Bool = false,
        debugIndex: Int? = nil
    ) {
        self.avatarUrl = avatarUrl
        self.size = size
        self.borderWidth = borderWidth
        self.borderColor = borderColor
        self.enablePreview = enablePreview
        self.allowEdit = allowEdit
        self.showNewMusicIndicator = showNewMusicIndicator
        self.userId = userId
        self.isCurrentUser = isCurrentUser
        self.debugIndex = debugIndex
    }
    #else
    init(
        avatarUrl: String?, 
        size: CGFloat = 56,
        borderWidth: CGFloat = 0,
        borderColor: Color = .clear,
        enablePreview: Bool = false,
        allowEdit: Bool = false,
        showNewMusicIndicator: Bool = false,
        userId: String? = nil,
        isCurrentUser: Bool = false
    ) {
        self.avatarUrl = avatarUrl
        self.size = size
        self.borderWidth = borderWidth
        self.borderColor = borderColor
        self.enablePreview = enablePreview
        self.allowEdit = allowEdit
        self.showNewMusicIndicator = showNewMusicIndicator
        self.userId = userId
        self.isCurrentUser = isCurrentUser
    }
    #endif
    
    var body: some View {
        // Prefer stable cache key by userId when enabled to avoid signed URL churn
        let url = URL(string: avatarUrl ?? "")
        let stableKey = (PerformanceFeatures.enableStableAvatarCacheKey ? (userId.map { "avatar:user:\($0)" }) : nil)
        let source: Source? = {
            guard let url = url else { return nil }
            if let stableKey = stableKey {
                return .network(ImageResource(downloadURL: url, cacheKey: stableKey))
            } else {
                return .network(ImageResource(downloadURL: url))
            }
        }()
        KFImage(source: source)
            .placeholder {
                avatarPlaceholder
            }
            .setProcessor(DownsamplingImageProcessor(size: CGSize(width: size * UIScreen.main.scale, height: size * UIScreen.main.scale)))
            .scaleFactor(UIScreen.main.scale)
            .fade(duration: 0.25)
            .cacheOriginalImage()
            .onSuccess { result in
                // Store under stable key too for future reuse if enabled
                if let stableKey = stableKey {
                    KingfisherManager.shared.cache.store(result.image, forKey: stableKey)
                }
                #if DEBUG
                let key = stableKey ?? (avatarUrl ?? "")
                let durationMs = (CFAbsoluteTimeGetCurrent() - __creationTime) * 1000
                if let idx = debugIndex, idx < 8 {
                    print(String(format: "PERF Avatar success: idx=%d key=%@ hit=%@ duration=%.0f ms", idx, key, __debugHitType, durationMs))
                } else {
                    print(String(format: "PERF Avatar success: key=%@ hit=%@ duration=%.0f ms", key, __debugHitType, durationMs))
                }
                #endif
            }
            .onFailure { _ in }
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(circleOverlays)
            .modifier(ProfileAvatarTapModifier(enablePreview: enablePreview, showFullScreenPreview: $showFullScreenPreview))
            .fullScreenCover(isPresented: $showFullScreenPreview) {
                AvatarFullScreenView(
                    avatarUrl: avatarUrl,
                    allowEdit: allowEdit
                )
            }
            // Force rebuild when global image reload version changes
            .id(imageReloadManager.version)
            .onAppear {
                #if DEBUG
                // Log whether image exists in memory or disk cache for hit/miss analysis
                let key = stableKey ?? (avatarUrl ?? "")
                if let idx = debugIndex, idx < 8 {
                    print("PERF Avatar start: idx=\(idx) key=\(key)")
                }
                KingfisherManager.shared.cache.retrieveImage(forKey: key) { result in
                    switch result {
                    case .success(let v):
                        if v.image != nil {
                            let src: String
                            switch v.cacheType {
                            case .memory: src = "memory"
                            case .disk: src = "disk"
                            default: src = "none"
                            }
                            __debugHitType = src
                            print("PERF Avatar cache hit: key=\(key) source=\(src)")
                        } else {
                            __debugHitType = "none"
                            print("PERF Avatar cache miss: key=\(key)")
                        }
                    case .failure:
                        __debugHitType = "none"
                        print("PERF Avatar cache miss: key=\(key)")
                    }
                }
                #endif
            }
    }
    
    @ViewBuilder
    private var circleOverlays: some View {
        Circle()
            .stroke(borderColor, lineWidth: borderWidth)
        
        if showNewMusicIndicator, let userId = userId, newMusicService.hasNewMusic(for: userId) {
            Circle()
                .stroke(Color.blue, lineWidth: 2)
                .frame(width: size + 6, height: size + 6)
        }
    }

    private var avatarPlaceholder: some View {
        Circle()
            .fill(Color(.systemGray4))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.4))
                    .foregroundColor(.gray)
            )
            .overlay(circleOverlays)
    }
}

// MARK: - Full-Screen Avatar Viewer

private struct AvatarFullScreenView: View {
    let avatarUrl: String?
    let allowEdit: Bool
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var profileViewModel: ProfileViewModel
    @EnvironmentObject private var authViewModel: AuthViewModel

    @State private var isEditProfilePresented = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            if let avatarUrlString = avatarUrl, let url = URL(string: avatarUrlString), !avatarUrlString.isEmpty {
                KFImage(url)
                    .fade(duration: 0.25)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            }

            Button(action: { dismiss() }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.white)
                    .padding()
            }

            if allowEdit {
                VStack {
                    Spacer()
                    Button(action: { isEditProfilePresented = true }) {
                        HStack {
                            Image(systemName: "pencil")
                            Text("Edit Photo")
                        }
                        .font(.headline)
                        .padding()
                        .background(Color.white.opacity(0.8))
                        .clipShape(Capsule())
                        .padding(.bottom, 40)
                    }
                }
            }
        }
        .sheet(isPresented: $isEditProfilePresented, onDismiss: {
            Task {
                await profileViewModel.fetchUserProfile()
            }
        }) {
            EditProfileView()
                .environmentObject(profileViewModel)
                .environmentObject(authViewModel)
        }
    }
}

// MARK: - Custom Tap Modifier
struct ProfileAvatarTapModifier: ViewModifier {
    let enablePreview: Bool
    @Binding var showFullScreenPreview: Bool
    
    func body(content: Content) -> some View {
        if enablePreview {
            content
                .onTapGesture {
                    showFullScreenPreview = true
                }
        } else {
            content
        }
    }
}

// Convenience initializers for common sizes
extension ProfileAvatar {
    static func small(avatarUrl: String?, userId: String? = nil, showNewMusicIndicator: Bool = false) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 40, showNewMusicIndicator: showNewMusicIndicator, userId: userId)
    }
    
    static func medium(avatarUrl: String?, userId: String? = nil, showNewMusicIndicator: Bool = false) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 56, showNewMusicIndicator: showNewMusicIndicator, userId: userId)
    }
    
    static func large(avatarUrl: String?, userId: String? = nil, showNewMusicIndicator: Bool = false) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 110, borderWidth: 2, borderColor: .black, showNewMusicIndicator: showNewMusicIndicator, userId: userId)
    }
    
    static func extraLarge(avatarUrl: String?, userId: String? = nil, showNewMusicIndicator: Bool = false) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 120, borderWidth: 2, borderColor: .black, showNewMusicIndicator: showNewMusicIndicator, userId: userId)
    }
}

// MARK: - Convenience Extensions for Comment Contexts
extension ProfileAvatar {
    static func tappable(
        avatarUrl: String?,
        authorId: UUID?,
        size: CGFloat = 40,
        onUserTapped: (() -> Void)? = nil
    ) -> some View {
        Group {
            if let authorId = authorId {
                if let onUserTapped = onUserTapped {
                    Button(action: onUserTapped) {
                        ProfileAvatar(avatarUrl: avatarUrl, size: size)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId, showCustomNavBar: true)) {
                        ProfileAvatar(avatarUrl: avatarUrl, size: size)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            } else {
                ProfileAvatar(avatarUrl: avatarUrl, size: size)
            }
        }
    }
    
    static func smallTappable(
        avatarUrl: String?,
        authorId: UUID?,
        onUserTapped: (() -> Void)? = nil
    ) -> some View {
        tappable(avatarUrl: avatarUrl, authorId: authorId, size: 32, onUserTapped: onUserTapped)
    }
}
