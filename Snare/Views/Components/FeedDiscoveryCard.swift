import SwiftUI

/// Card for discovery shares in feed – emphasises artwork with a discovery pill and user overlay.
struct FeedDiscoveryCard: View {
    let discovery: Discovery
    let profile: Profile?
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil
    var onAlbumArtTapped: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onReport: (() -> Void)? = nil

    // MARK: - Helpers
    private var song: Song? { discovery.toSong() }
    private var username: String { profile?.displayName ?? profile?.username ?? "Unknown" }
    private var avatarUrl: String? { profile?.avatar_url }
    private var title: String { song?.title ?? discovery.title ?? "Unknown" }
    private var artist: String { song?.artist ?? discovery.artist ?? "" }
    
    // Check if current user is the creator
    private var isCurrentUserCreator: Bool {
        guard let currentUserId = AuthService.shared.session?.user.id else { 
            print("🐛 [FeedDiscoveryCard] No current user ID found")
            return false 
        }
        let discoveryUserIdLower = discovery.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        let altCurrentIdLower = String(describing: currentUserId).lowercased()
        let isCreator = discoveryUserIdLower == currentIdLower || discoveryUserIdLower == altCurrentIdLower
        
        print("🐛 [FeedDiscoveryCard] Ownership check:")
        print("🐛   Discovery user ID: \(discovery.userId)")
        print("🐛   Current user ID: \(currentUserId.uuidString)")
        print("🐛   Is creator: \(isCreator)")
        
        return isCreator
    }

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // User info row (moved above artwork)
            HStack(spacing: 6) {
                // Smaller avatar (24x24) for compact header
                ProfileAvatar(avatarUrl: avatarUrl, size: 24)

                Text(username)
                    .appTextStyle(.secondary)
                    .lineLimit(1)
                
                Spacer()
                
                // Timestamp in top right
                Text(discovery.createdAt.smartTimeAgoDisplay())
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 4)
            
            // Artwork (uses shared MusicArtworkView for consistent loading)
            ZStack(alignment: .topLeading) {
                if let song = song {
                    MusicArtworkView(song: song)
                        .aspectRatio(1, contentMode: .fill)
                } else {
                    Color(.secondarySystemBackground)
                        .aspectRatio(1, contentMode: .fill)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(discoveryPill, alignment: .topLeading)
            .onTapGesture {
                onAlbumArtTapped?()
            }

            // Album title and artist details
            VStack(alignment: .leading, spacing: 6) {
                // Album title and artist (clearly distinguished from comments)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if !artist.isEmpty {
                        Text(artist)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                // User's message/comment (if any)
                if let message = discovery.message, !message.isEmpty {
                    Text(message)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.primary)
                        .lineLimit(3)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 4)

            // Social bar (likes / comments / share) – simplified for discoveries
            HStack(spacing: 20) {
                Button(action: toggleLike) {
                    HStack(spacing: 4) {
                        Image(systemName: isLiked ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(isLiked ? .red : .secondary)
                        if likeCount > 0 {
                            Text("\(likeCount)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(isLiked ? .red : .secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.clear, lineWidth: 1)
                            )
                    )
                    .contentShape(Rectangle())
                    .scaleEffect(1.0)
                    .animation(.easeInOut(duration: 0.1), value: isLiked)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: { onCardTapped?() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "message")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                        if commentCount > 0 {
                            Text("\(commentCount)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.clear, lineWidth: 1)
                            )
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: { onCardTapped?() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.clear, lineWidth: 1)
                            )
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
            }
            .foregroundColor(.secondary)
            .padding(.horizontal, 4)
        }
        .padding(12)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 4)
        .contentShape(Rectangle())
        .simultaneousGesture(
            TapGesture()
                .onEnded { _ in
                    print("🐛 [FeedDiscoveryCard] Tap gesture triggered")
                    onCardTapped?()
                }
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5)
                .onEnded { _ in
                    print("🐛 [FeedDiscoveryCard] Long press detected")
                    print("🐛   Is current user creator: \(isCurrentUserCreator)")
                    if isCurrentUserCreator {
                        print("🐛   Showing options sheet")
                        showOptionsSheet = true
                    } else {
                        print("🐛   Not showing options sheet - user is not creator")
                    }
                }
        )
        .contextMenu {
            if isCurrentUserCreator {
                Button(role: .destructive) {
                    print("🐛 [FeedDiscoveryCard] Context menu delete tapped")
                    onDelete?()
                } label: {
                    Label("Delete Discovery", systemImage: "trash")
                }
            }
        }
        .onAppear {
            loadSocialData()
        }
        .sheet(isPresented: $showOptionsSheet) {
            DiscoveryOptionsSheet(
                isCurrentUserCreator: isCurrentUserCreator,
                onDelete: { 
                    print("🐛 [FeedDiscoveryCard] Options sheet delete tapped")
                    onDelete?() 
                },
                onReport: { 
                    print("🐛 [FeedDiscoveryCard] Options sheet report tapped")
                    onReport?() 
                }
            )
        }
    }

    // MARK: - Subviews
    private var discoveryPill: some View {
        Text("DISCOVERY")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                LinearGradient(
                    colors: [Color.purple, Color.indigo],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(Capsule())
            .padding(6)
    }

    // MARK: - Social State
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var showOptionsSheet = false

    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared

    private func toggleLike() {
        // Simple optimistic toggle – backend integration TBD
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
    }

    private func loadSocialData() {
        Task {
            await loadCommentCount()
            // TODO: Add like count loading for discoveries when backend supports it
        }
    }

    private func loadCommentCount() async {
        do {
            let count = try await discoveryCommentService.getCommentCount(for: discovery.id)
            await MainActor.run {
                commentCount = count
            }
        } catch {
            print("Error loading comment count: \(error)")
            await MainActor.run {
                commentCount = 0
            }
        }
    }
} 
