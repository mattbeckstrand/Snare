import SwiftUI

/// Card for discovery shares in feed – emphasises artwork with a discovery pill and user overlay.
struct FeedDiscoveryCard: View {
    let discovery: Discovery
    let profile: Profile?
    var showShadow: Bool = true // NEW
    var showBackground: Bool = true // NEW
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
            // Current user ID not found – cannot determine ownership
            return false 
        }
        let discoveryUserIdLower = discovery.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        return discoveryUserIdLower == currentIdLower
    }

    // MARK: - Body
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header with user info and discovery pill
            HStack(alignment: .top, spacing: 8) {
                if let url = avatarUrl, let userID = UUID(uuidString: profile?.id ?? "") {
                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                        HStack(spacing: 8) {
                            ProfileAvatar(
                                avatarUrl: url, 
                                size: 32
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(username)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.primary)
                                Text(discovery.createdAt.formatted(date: .abbreviated, time: .omitted))
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    HStack(spacing: 8) {
                        if let url = avatarUrl {
                            ProfileAvatar(
                                avatarUrl: url, 
                                size: 32
                            )
                        } else {
                            Image(systemName: "person.circle.fill")
                                .font(.system(size: 32))
                                .foregroundColor(.secondary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(username)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.primary)
                            Text(discovery.createdAt.formatted(date: .abbreviated, time: .omitted))
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                    }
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
                        ArtworkView(item: .song(song))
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
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(3)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 8)

            // Social bar – evenly spaced buttons
            HStack {
                // Comment button
                Button(action: { onCardTapped?() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "message")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)

                        if commentCount > 0 {
                            Text("\(commentCount)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                                .fixedSize()
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .buttonStyle(PlainButtonStyle())

                Spacer()

                // Repost button
                Button(action: { toggleRepost() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(isReposted ? .blue : .secondary)

                        if repostCount > 0 {

                            Text("\(repostCount)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(isReposted ? .blue : .secondary)
                                .fixedSize()
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                    .scaleEffect(1.0)
                    .animation(.easeInOut(duration: 0.1), value: isReposted)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isLoadingRepost)
                .allowsHitTesting(!isLoadingRepost)

                Spacer()

                // Like button
                Button(action: toggleLike) {
                    HStack(spacing: 4) {
                        if isLoadingLike {
                            ProgressView().scaleEffect(0.5)
                        } else {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(isLiked ? .red : .secondary)
                        }

                        if likeCount > 0 && !isLoadingLike {
                            Text("\(likeCount)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(isLiked ? .red : .secondary)
                                .fixedSize()
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                    .scaleEffect(1.0)
                    .animation(.easeInOut(duration: 0.1), value: isLiked)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isLoadingLike)
                .allowsHitTesting(!isLoadingLike)

                Spacer()

                // Share button
                Button(action: { showShareSheet = true }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 4)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .foregroundColor(.secondary)
            .padding(.horizontal, 12)
        }
        .padding(12)
        .background(showBackground ? Color(.systemBackground) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: showBackground ? 16 : 0, style: .continuous))
        .shadow(color: showShadow ? Color.black.opacity(0.08) : .clear, radius: showShadow ? 6 : 0, x: 0, y: 4)
        .contentShape(Rectangle())
        .onTapGesture {
            onCardTapped?()
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            if isCurrentUserCreator {
                showOptionsSheet = true
            }
        }
        .contextMenu {
            if isCurrentUserCreator {
                Button(role: .destructive) {
                    onDelete?()
                } label: {
                    Label("Delete Discovery", systemImage: "trash")
                }
            } else {
                Button {
                    showReportSheet = true
                } label: {
                    Label("Report Discovery", systemImage: "exclamationmark.bubble")
                }
            }
        }
        .onAppear {
            Task {
                await loadSocialData()
            }
        }
        .onReceive(socialStateManager.discoveryStatePublisher(for: discovery.id.uuidString)) { state in
            // Update local state from social state manager
            isLiked = state.isLiked
            likeCount = state.likeCount
            isReposted = state.isReposted
            repostCount = state.repostCount
            commentCount = state.commentCount
        }
        .sheet(isPresented: $showOptionsSheet) {
            DiscoveryOptionsSheet(
                isCurrentUserCreator: isCurrentUserCreator,
                onDelete: { 
                    onDelete?() 
                },
                onReport: { 
                    showReportSheet = true
                }
            )
        }
        .sheet(isPresented: $showReportSheet) {
            ReportDiscoverySheet(
                discovery: discovery,
                onDismiss: {
                    showReportSheet = false
                }
            )
        }
        .sheet(isPresented: $showShareSheet) {
            DiscoveryShareSheet(
                discovery: discovery,
                onDismiss: {
                    showShareSheet = false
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
    @State private var showReportSheet = false
    @State private var showShareSheet = false
    
    // Repost state
    @State private var isReposted = false
    @State private var repostCount = 0
    @State private var isLoadingRepost = false

    @StateObject private var discoveryService = DiscoveryService.shared
    @StateObject private var discoveryCommentService = DiscoveryCommentService.shared
    @StateObject private var socialStateManager = SocialStateManager.shared

    private func toggleLike() {
        guard !isLoadingLike else { return }
        
        isLoadingLike = true
        let wasLiked = isLiked

        // Optimistic UI update
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
        
        // Update social state manager immediately for optimistic UI
        socialStateManager.updateDiscoveryLikeState(
            for: discovery.id.uuidString,
            isLiked: isLiked,
            likeCount: likeCount
        )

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
                // Revert on error
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount += wasLiked ? 1 : -1
                    isLoadingLike = false
                    // Revert social state manager on error
                    socialStateManager.updateDiscoveryLikeState(
                        for: discovery.id.uuidString,
                        isLiked: wasLiked,
                        likeCount: likeCount
                    )
                }
            }
        }
    }
    
    private func toggleRepost() {
        guard !isLoadingRepost else { return }
        isLoadingRepost = true
        
        let wasReposted = isReposted
        
        // Optimistic UI update
        isReposted.toggle()
        repostCount += isReposted ? 1 : -1
        
        // Update social state manager immediately for optimistic UI
        socialStateManager.updateDiscoveryRepostState(
            for: discovery.id.uuidString,
            isReposted: isReposted,
            repostCount: repostCount
        )
        
        Task {
            do {
                if wasReposted {
                    try await RepostService.shared.deleteRepost(contentType: .discovery, contentId: discovery.id)
                } else {
                    try await RepostService.shared.createRepost(contentType: .discovery, contentId: discovery.id)
                }
                
                // Refresh data after operation
                await loadRepostStatus()
                await loadRepostCount()
                
                await MainActor.run { isLoadingRepost = false }
            } catch {
                // Revert on error
                await MainActor.run {
                    isReposted = wasReposted
                    repostCount += wasReposted ? 1 : -1
                    isLoadingRepost = false
                    // Revert social state manager on error
                    socialStateManager.updateDiscoveryRepostState(
                        for: discovery.id.uuidString,
                        isReposted: wasReposted,
                        repostCount: repostCount
                    )
                }
            }
        }
    }

    private func loadSocialData() async {
        await loadLikeStatus()
        await loadLikeCount()
        await loadCommentCount()
        await loadRepostStatus()
        await loadRepostCount()
    }
    
    private func loadLikeStatus() async {
        do {
            let liked = try await discoveryService.hasLikedDiscovery(discovery.id.uuidString)
            await MainActor.run { 
                isLiked = liked
                // Update social state manager
                socialStateManager.updateDiscoveryLikeState(
                    for: discovery.id.uuidString,
                    isLiked: liked,
                    likeCount: likeCount
                )
            }
        } catch {
        }
    }
    
    private func loadLikeCount() async {
        do {
            let count = try await discoveryService.getLikeCount(for: discovery.id.uuidString)
            await MainActor.run { 
                likeCount = count
                // Update social state manager
                socialStateManager.updateDiscoveryLikeState(
                    for: discovery.id.uuidString,
                    isLiked: isLiked,
                    likeCount: count
                )
            }
        } catch {
        }
    }
    
    private func loadCommentCount() async {
        do {
            let count = try await discoveryCommentService.getCommentCount(for: discovery.id.uuidString)
            await MainActor.run { 
                commentCount = count
                // Update social state manager
                socialStateManager.updateDiscoveryCommentCount(for: discovery.id.uuidString, commentCount: count)
            }
        } catch {
        }
    }
    
    private func loadRepostStatus() async {
        do {
            let reposted = try await RepostService.shared.hasReposted(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { 
                isReposted = reposted
                // Update social state manager
                socialStateManager.updateDiscoveryRepostState(
                    for: discovery.id.uuidString,
                    isReposted: reposted,
                    repostCount: repostCount
                )
            }
        } catch {
        }
    }
    
    private func loadRepostCount() async {
        do {
            let count = try await RepostService.shared.getRepostCount(contentType: .discovery, contentId: discovery.id)
            await MainActor.run { 
                repostCount = count
                // Update social state manager
                socialStateManager.updateDiscoveryRepostState(
                    for: discovery.id.uuidString,
                    isReposted: isReposted,
                    repostCount: count
                )
            }
        } catch {
        }
    }
} 
