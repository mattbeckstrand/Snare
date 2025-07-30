import SwiftUI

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
    
    @State private var imageLoadFailed = false
    // Controls presentation of the full-screen image viewer
    @State private var isPreviewPresented = false
    @State private var retryCount = 0
    @StateObject private var newMusicService = NewMusicIndicatorService.shared
    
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
    
    var body: some View {
        let avatarContent = Group {
            if let avatarUrl = avatarUrl, !avatarUrl.isEmpty, !imageLoadFailed {
                CachedAsyncImage(urlString: avatarUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(borderColor, lineWidth: borderWidth)
                        )
                        .overlay(
                            // Blue circle indicator for new music
                            Group {
                                if showNewMusicIndicator, 
                                   let userId = userId,
                                   newMusicService.hasNewMusic(for: userId) {
                                    Circle()
                                        .stroke(Color.blue, lineWidth: 2)
                                        .frame(width: size + 6, height: size + 6)
                                }
                            }
                        )
                        .overlay(
                            // Special indicator for current user (green border)
                            Group {
                                if isCurrentUser {
                                    Circle()
                                        .stroke(Color.green, lineWidth: 3)
                                        .frame(width: size + 8, height: size + 8)
                                }
                            }
                        )
                        .allowsHitTesting(true)
                        .onAppear {
                            print("✅ [ProfileAvatar] Successfully loaded image for: \(avatarUrl)")
                        }
                } placeholder: {
                    // Show loading or failed state
                    if ImageCacheService.shared.isLoading(urlString: avatarUrl) {
                        ProgressView()
                            .frame(width: size, height: size)
                            .clipShape(Circle())
                            .onAppear {
                                print("⏳ [ProfileAvatar] Loading image for: \(avatarUrl)")
                            }
                    } else {
                        avatarPlaceholder
                            .onAppear {
                                // If we're showing placeholder but should have an image, log it
                                if !avatarUrl.isEmpty {
                                    print("⚠️ [ProfileAvatar] Showing placeholder for: \(avatarUrl)")
                                    ImageCacheService.shared.logCacheStatus()
                                    
                                    // PHASE 1 OPTIMIZATION: Preload with high priority for profile avatars
                                    ImageCacheService.shared.preloadImage(urlString: avatarUrl, priority: .high)
                                    
                                    // Retry loading after a delay if we haven't tried too many times
                                    if retryCount < 2 {
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                            retryCount += 1
                                            print("🔄 [ProfileAvatar] Retrying load (\(retryCount)/2) for: \(avatarUrl)")
                                            ImageCacheService.shared.preloadImage(urlString: avatarUrl, priority: .high)
                                        }
                                    }
                                }
                            }
                    }
                }
            } else {
                avatarPlaceholder
                    .onAppear {
                        if let avatarUrl = avatarUrl, !avatarUrl.isEmpty {
                            print("❌ [ProfileAvatar] No avatar URL or load failed for: \(avatarUrl)")
                        }
                    }
            }
        }
        .id(avatarUrl ?? "placeholder")

        Group {
            if enablePreview {
                avatarContent
                    .onTapGesture {
                        if let avatarUrl = avatarUrl, !avatarUrl.isEmpty {
                            isPreviewPresented = true
                        }
                    }
                    .fullScreenCover(isPresented: $isPreviewPresented) {
                        AvatarFullScreenView(avatarUrl: avatarUrl, allowEdit: allowEdit)
                    }
            } else {
                avatarContent
            }
        }
        .onChange(of: avatarUrl) { _ in
            // Reset failed state when URL changes
            imageLoadFailed = false
            retryCount = 0
        }
    }
    
    private var avatarPlaceholder: some View {
        Circle()
            .fill(Color(.systemGray6))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.4))
                    .foregroundColor(.gray)
            )
            .overlay(
                Circle()
                    .stroke(borderColor, lineWidth: borderWidth)
            )
            .overlay(
                // Blue circle indicator for new music (placeholder version)
                Group {
                    if showNewMusicIndicator, 
                       let userId = userId,
                       newMusicService.hasNewMusic(for: userId) {
                        Circle()
                            .stroke(Color.blue, lineWidth: 2)
                            .frame(width: size + 6, height: size + 6)
                    }
                }
            )
            .overlay(
                // Special indicator for current user (placeholder version)
                Group {
                    if isCurrentUser {
                        Circle()
                            .stroke(Color.green, lineWidth: 3)
                            .frame(width: size + 8, height: size + 8)
                    }
                }
            )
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

            if let avatarUrl = avatarUrl, !avatarUrl.isEmpty {
                CachedAsyncImage(urlString: avatarUrl) { image in
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } placeholder: {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                }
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
        // Allow swiping up to dismiss in addition to the close button.
        .gesture(
            DragGesture()
                .onEnded { value in
                    if value.translation.height < -100 {
                        dismiss()
                    }
                }
        )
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
