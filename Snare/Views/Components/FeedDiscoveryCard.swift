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
        VStack(alignment: .leading, spacing: 0) {
            // Header with user info and discovery pill
            HStack(alignment: .top, spacing: 8) {
                Button(action: { onUserTapped?() }) {
                    if let url = avatarUrl {
                        ProfileAvatar(avatarUrl: url, size: 32)
                    } else {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 32))
                            .foregroundColor(.secondary)
                    }
                }
                .buttonStyle(PlainButtonStyle())
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(username)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(discovery.createdAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                discoveryPill
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            
            // Artwork with overlay
            if let song = song {
                Button(action: { onAlbumArtTapped?() }) {
                    ZStack(alignment: .topTrailing) {
                        MusicArtworkView(song: song)
                            .frame(maxWidth: .infinity)
                            .aspectRatio(1, contentMode: .fit)
                            .clipped()
                            .cornerRadius(12)
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                // Title and artist
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if !artist.isEmpty {
                        Text(artist)
                            .font(.system(size: 14))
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

            // Social bar - consistent order: Comment, Repost, Like, Share
            HStack(spacing: 20) {
                // Comment button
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

                // Repost button (placeholder for future implementation)
                Button(action: { toggleRepost() }) {
                    HStack(spacing: 4) {
                        Image(systemName: isReposted ? "arrow.2.squarepath.fill" : "arrow.2.squarepath")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(isReposted ? .green : .secondary)
                        if repostCount > 0 {
                            Text("\(repostCount)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(isReposted ? .green : .secondary)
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
                    .animation(.easeInOut(duration: 0.1), value: isReposted)
                }
                .buttonStyle(PlainButtonStyle())

                // Like button - isolated to prevent navigation
                Button(action: toggleLike) {
                    HStack(spacing: 4) {
                        if isLoadingLike {
                            ProgressView().scaleEffect(0.4)
                        } else {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(isLiked ? .red : .secondary)
                        }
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
                .disabled(isLoadingLike)
                .allowsHitTesting(!isLoadingLike)

                // Share button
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
        .onTapGesture {
            print("🐛 [FeedDiscoveryCard] Card tap gesture triggered")
            onCardTapped?()
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            print("🐛 [FeedDiscoveryCard] Long press detected")
            print("🐛   Is current user creator: \(isCurrentUserCreator)")
            if isCurrentUserCreator {
                print("🐛   Showing options sheet")
                showOptionsSheet = true
            } else {
                print("🐛   Not showing options sheet - user is not creator")
            }
        }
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
            Task {
                await loadSocialData()
            }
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
    @State private var isLoadingLike = false
    @State private var showOptionsSheet = false
    
    // Repost state (placeholder for future implementation)
    @State private var isReposted = false
    @State private var repostCount = 0

    @StateObject private var discoveryService = DiscoveryService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared

    private func toggleLike() {
        guard !isLoadingLike else { return }
        print("🐛 [FeedDiscoveryCard] toggleLike called for discovery: \(discovery.id)")
        
        isLoadingLike = true
        let wasLiked = isLiked

        // Optimistic UI update
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1

        Task {
            do {
                if wasLiked {
                    try await discoveryService.unlikeDiscovery(discovery.id.uuidString)
                } else {
                    try await discoveryService.likeDiscovery(discovery.id.uuidString)
                }
                // Refresh data after operation
                await loadLikeStatus()
                await loadLikeCount()
                
                await MainActor.run { isLoadingLike = false }
            } catch {
                print("❌ Error toggling like: \(error.localizedDescription)")
                // Revert on error
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount += wasLiked ? 1 : -1
                    isLoadingLike = false
                }
            }
        }
    }
    
    private func toggleRepost() {
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        // TODO: Add backend logic for reposting
        print("Repost toggled: \(isReposted)")
    }

    private func loadSocialData() async {
        await loadLikeStatus()
        await loadLikeCount()
        await loadCommentCount()
    }
    
    private func loadLikeStatus() async {
        do {
            let liked = try await discoveryService.hasLikedDiscovery(discovery.id.uuidString)
            await MainActor.run { isLiked = liked }
        } catch {
            print("❌ Error loading like status: \(error.localizedDescription)")
        }
    }
    
    private func loadLikeCount() async {
        do {
            let count = try await discoveryService.getLikeCount(for: discovery.id.uuidString)
            await MainActor.run { likeCount = count }
        } catch {
            print("❌ Error loading like count: \(error.localizedDescription)")
        }
    }
    
    private func loadCommentCount() async {
        do {
            let count = try await discoveryCommentService.getCommentCount(for: discovery.id.uuidString)
            await MainActor.run { commentCount = count }
        } catch {
            print("❌ Error loading comment count: \(error.localizedDescription)")
        }
    }
    
    private func loadRepostStatus() async {
        // For now, we'll implement a simple repost system
        // In a real app, you'd want to check a reposts table
        await MainActor.run {
            self.isReposted = false
            self.repostCount = 0
        }
    }
} 
