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
                // Check if this is a local asset (like "logo_bw" for Snare dummy data)
                if avatarUrl == "logo_bw" {
                    Image("logo_bw")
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
                } else {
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

                        .allowsHitTesting(true)
                        .onAppear {
                        }
                } placeholder: {
                    // ULTRA-FAST: Always show placeholder instead of loading circles
                    avatarPlaceholder
                        .onAppear {
                            // ULTRA-FAST: If we're showing placeholder but should have an image, preload it aggressively
                            if !avatarUrl.isEmpty {
                                
                                // ULTRA-FAST: Use immediate preloading for profile avatars
                                ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
                                
                                // ULTRA-FAST: More aggressive retry strategy
                                if retryCount < 2 { // ULTRA-FAST: Increased from 1 to 2 retries
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { // ULTRA-FAST: Faster retry from 0.2 to 0.1
                                        retryCount += 1
                                        ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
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
                        }
                    }
            }
        }
        .id(avatarUrl ?? "placeholder")
        // ULTRA-FAST: Preload image as soon as URL is available
        .onAppear {
            if let avatarUrl = avatarUrl, !avatarUrl.isEmpty {
                // ULTRA-FAST: Start preloading immediately when view appears
                ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
            }
        }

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
        .onChange(of: avatarUrl) { _, newUrl in
            // ULTRA-FAST: Reset failed state when URL changes and preload new image
            imageLoadFailed = false
            retryCount = 0
            
            // ULTRA-FAST: Preload new image immediately when URL changes
            if let newUrl = newUrl, !newUrl.isEmpty {
                ImageCacheService.shared.immediatePreloadProfileImage(urlString: newUrl)
            }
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

// MARK: - Convenience Extensions for Comment Contexts
extension ProfileAvatar {
    /// Creates a tappable profile avatar specifically for comment contexts
    /// - Parameters:
    ///   - avatarUrl: The URL of the avatar image
    ///   - authorId: The UUID of the author for navigation
    ///   - size: The size of the avatar
    ///   - onUserTapped: Optional callback for custom navigation (useful in sheet contexts)
    /// - Returns: A view with the profile avatar that can be tapped for navigation
    static func tappable(
        avatarUrl: String?,
        authorId: UUID?,
        size: CGFloat = 40,
        onUserTapped: (() -> Void)? = nil
    ) -> some View {
        Group {
            if let authorId = authorId {
                if let onUserTapped = onUserTapped {
                    // Use callback when provided (for sheet/fullScreenCover contexts)
                    Button(action: onUserTapped) {
                        ProfileAvatar(avatarUrl: avatarUrl, size: size)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    // Use NavigationLink when no callback provided (for normal navigation contexts)
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: authorId)) {
                        ProfileAvatar(avatarUrl: avatarUrl, size: size)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            } else {
                // Fallback: non-tappable avatar if no author ID
                ProfileAvatar(avatarUrl: avatarUrl, size: size)
            }
        }
    }
    
    /// Creates a small tappable profile avatar for comment contexts
    /// - Parameters:
    ///   - avatarUrl: The URL of the avatar image
    ///   - authorId: The UUID of the author for navigation
    ///   - onUserTapped: Optional callback for custom navigation
    /// - Returns: A small tappable profile avatar
    static func smallTappable(
        avatarUrl: String?,
        authorId: UUID?,
        onUserTapped: (() -> Void)? = nil
    ) -> some View {
        tappable(avatarUrl: avatarUrl, authorId: authorId, size: 32, onUserTapped: onUserTapped)
    }
} 
