
import SwiftUI

// Needed for playing songs and managing follow state
// MusicServiceManager is used to trigger playback, RelationshipService provides follow/unfollow helpers.
// No additional frameworks required.

struct AdaptiveColors {
    static let cardBackground = Color("CardBackground", bundle: nil)
}

struct TastemakerCardView: View {
    let tastemaker: Tastemaker
    let preloadedRelationshipStatus: RelationshipStatus?
    
    // Relationship state for follow button
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var reviewCount: Int? = nil
    @ObservedObject private var player = MusicServiceManager.shared

    // Navigation helpers
    @State private var showProfile = false
    @State private var selectedSongForDetail: Song?
    @Environment(\.colorScheme) private var colorScheme
    
    // Default initializer for backward compatibility
    init(tastemaker: Tastemaker) {
        self.tastemaker = tastemaker
        self.preloadedRelationshipStatus = nil
    }
    
    // Optimized initializer with preloaded relationship status
    init(tastemaker: Tastemaker, relationshipStatus: RelationshipStatus) {
        self.tastemaker = tastemaker
        self.preloadedRelationshipStatus = relationshipStatus
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Hidden NavigationLink for programmatic navigation (moved out of HStack to avoid extra spacing)
            NavigationLink(destination: destinationProfileView, isActive: $showProfile) { EmptyView() }.hidden()

            // Header
            HStack(alignment: .top, spacing: 12) {
                // Avatar + name navigate to profile
                if let userID = UUID(uuidString: tastemaker.profile.id) {
                    NavigationLink(destination: UserProfileView(userID: userID)) {
                        ProfileAvatar(avatarUrl: tastemaker.profile.avatar_url, size: 54)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar(avatarUrl: tastemaker.profile.avatar_url, size: 54)
                }

                VStack(alignment: .leading, spacing: 4) {
                    // Name with badges
                    HStack(alignment: .center, spacing: 4) {
                        if let userID = UUID(uuidString: tastemaker.profile.id) {
                            NavigationLink(destination: UserProfileView(userID: userID)) {
                                Text(tastemaker.profile.displayName ?? tastemaker.profile.username ?? "Tastemaker")
                                    .appTextStyle(.secondary)
                                    .appForeground(AppColors.primary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .layoutPriority(1)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .minimumScaleFactor(0.8)
                            }
                            .buttonStyle(PlainButtonStyle())
                        } else {
                            Text(tastemaker.profile.displayName ?? tastemaker.profile.username ?? "Tastemaker")
                                .appTextStyle(.secondary)
                                .appForeground(AppColors.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .layoutPriority(1)
                                .fixedSize(horizontal: false, vertical: true)
                                .minimumScaleFactor(0.8)
                        }

                        if tastemaker.profile.tastemaker == true {
                            Image(systemName: "checkmark.seal.fill")
                                .appTextStyle(.caption)
                                .foregroundColor(.blue)
                        }

                        // Crown badge removed per new design
                    }

                    // Metrics: Followers and Reviews
                    HStack(spacing: 12) {
                        VStack(alignment: .center, spacing: 0) {
                            Text(formattedFollowerCount)
                                .appTextStyle(.caption)
                                .foregroundColor(Color.secondary)
                            Text("followers")
                                .appTextStyle(.footnote)
                                .foregroundColor(Color.secondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        VStack(alignment: .center, spacing: 0) {
                            Text(reviewCount != nil ? String(reviewCount!) : "—")
                                .appTextStyle(.caption)
                                .foregroundColor(Color.secondary)
                            Text("reviews")
                                .appTextStyle(.footnote)
                                .foregroundColor(Color.secondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                }

                Spacer()

                // Follow button (hidden for self or already following)
                if shouldShowFollowButton {
                    Button(action: handleFollowAction) {
                        Text(followButtonTitle)
                            .appTextStyle(.caption)
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(followButtonColor)
                            .cornerRadius(18)
                    }
                    .disabled(isProcessingFollow)
                }
            }
            
            // Now Playing
            if let song = tastemaker.lastListenedSong {
                VStack(alignment: .leading, spacing: 6) {
                    // Dynamic status based on last played time
                    let status = getPlayStatus(for: song)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(status.color)
                            .frame(width: 8, height: 8)
                        Text(status.text)
                            .appTextStyle(.caption)
                            .foregroundColor(status.color)
                    }
                    
                    HStack(spacing: 12) {
                        MusicArtworkView(song: song)
                            .frame(width: 48, height: 48)
                            .cornerRadius(8)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title.prefix(25))
                                .appTextStyle(.secondary)
                                .foregroundColor(Color.primary)
                            Text(song.artist)
                                .appTextStyle(.caption)
                                .foregroundColor(Color.secondary)
                        }
                        Spacer()
                        let canPlay = player.hasAnyConnection
                        let isCurrent = player.currentSong?.id == song.id && player.isPlaying
                        Button(action: {
                            Task {
                                _ = try? await MusicServiceManager.shared.playSong(song)
                            }
                        }) {
                            Image(systemName: isCurrent ? "pause.circle.fill" : (canPlay ? "play.circle.fill" : "play.circle"))
                                .appTextStyle(.title)
                                .foregroundColor(isCurrent ? .purple : (canPlay ? .purple : .gray))
                        }
                        .disabled(!canPlay)
                    }
                }
                .padding(6)
                .background(Color.secondary.opacity(colorScheme == .light ? 0.05 : 0.04))
                .cornerRadius(12)
                .padding(.bottom, 2)
                // Navigate to detail on tap (excluding play button)
                .onTapGesture {
                    selectedSongForDetail = song
                }
            }

            // Latest Pick
            if let discovery = tastemaker.latestDiscovery {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .foregroundColor(.purple)
                        Text("Latest Pick")
                            .appTextStyle(.caption)
                            .foregroundColor(.purple)
                        Text(discovery.createdAt.smartTimeAgoDisplay())
                            .appTextStyle(.caption)
                            .foregroundColor(.gray)

                    }

                    HStack(spacing: 12) {
                        if let discoverySong = discovery.toSong() {
                            MusicArtworkView(song: discoverySong)
                                .frame(width: 48, height: 48)
                                .cornerRadius(6)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(discovery.title?.prefix(25) ?? "Unknown")
                                .appTextStyle(.secondary)
                                .foregroundColor(Color.primary)
                            Text(discovery.artist ?? "Unknown")
                                .appTextStyle(.caption)
                                .foregroundColor(Color.secondary)
                        }
                        Spacer()
                    }
                }
                .onTapGesture {
                    if let song = discovery.toSong() {
                        selectedSongForDetail = song
                    }
                }
            }
        }
        .padding(16)
        .background(Color(colorScheme == .light ? UIColor.secondarySystemBackground : UIColor(red: 0.1, green: 0.1, blue: 0.16, alpha: 1)))
        .cornerRadius(20)
        .frame(width: 330)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.primary.opacity(0.05), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 3)
        // Removed preview modal fallback for play button
        // Song detail navigation sheet
        .sheet(item: $selectedSongForDetail) { song in
            NavigationView {
                NewSongDetailView(song: song)
            }
        }
        .onAppear {
            // Use preloaded status if available, otherwise load from API
            if let preloadedStatus = preloadedRelationshipStatus {
                relationshipStatus = preloadedStatus
            } else {
                loadRelationshipStatus()
            }
            loadReviewCount()
        }
    }

    // MARK: - Helpers

    private var destinationProfileView: some View {
        // Safely unwrap UUID – fallback blank view if invalid
        if let uuid = UUID(uuidString: tastemaker.profile.id) {
            return AnyView(ProfileNavigationHelper.profileView(for: uuid))
        } else {
            return AnyView(EmptyView())
        }
    }

    private var followButtonTitle: String {
        switch relationshipStatus {
        case .following: return "Following"
        case .pending:   return "Pending"
        case .notFollowing: return "Follow"
        case .isSelf: return "You"
        }
    }

    private var followButtonColor: Color {
        switch relationshipStatus {
        case .following, .pending: return Color.gray
        case .notFollowing: return Color.purple
        case .isSelf: return Color.gray.opacity(0.6)
        }
    }

    private var shouldShowFollowButton: Bool {
        switch relationshipStatus {
        case .notFollowing, .pending:
            return true
        case .following, .isSelf:
            return false
        }
    }

    private func handleFollowAction() {
        guard !isProcessingFollow,
              let targetUUID = UUID(uuidString: tastemaker.profile.id) else { return }

        // Determine the next relationship state and update UI immediately (optimistic UI)
        let isPrivate = tastemaker.profile.privacy_settings?.is_private_account ?? false
        let originalStatus = relationshipStatus
        let nextStatus: RelationshipStatus

        switch relationshipStatus {
        case .following, .pending:
            nextStatus = .notFollowing
        case .notFollowing:
            nextStatus = isPrivate ? .pending : .following
        case .isSelf:
            return // No-op for self
        }

        withAnimation {
            relationshipStatus = nextStatus
        }

        isProcessingFollow = true

        Task {
            do {
                switch nextStatus {
                case .notFollowing:
                    try await RelationshipService.shared.unfollow(userId: targetUUID)
                case .following, .pending:
                    try await RelationshipService.shared.follow(userId: targetUUID, isPrivate: isPrivate)
                case .isSelf:
                    break
                }
            } catch {
                // If the network call fails, roll back to the previous state
                await MainActor.run {
                    relationshipStatus = originalStatus
                }
                print("Follow action error: \(error.localizedDescription)")
            }
            await MainActor.run {
                isProcessingFollow = false
            }
        }
    }

    private func loadRelationshipStatus() {
        Task {
            guard let targetUUID = UUID(uuidString: tastemaker.profile.id) else { return }
            do {
                relationshipStatus = try await RelationshipService.shared.getRelationshipStatus(for: targetUUID)
            } catch {
                // Default to not following on error
                relationshipStatus = .notFollowing
            }
        }
    }

    private func loadReviewCount() {
        Task {
            do {
                let reviews = try await UnifiedReviewService.shared.fetchUserReviewsExcludingDiscoveries(userId: tastemaker.profile.id, limit: 1000, offset: 0)
                await MainActor.run {
                    reviewCount = reviews.count
                }
            } catch {
                await MainActor.run {
                    reviewCount = nil
                }
            }
        }
    }

    private var formattedFollowerCount: String {
        let count = tastemaker.profile.followerCount ?? 0
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else if count >= 1_000 {
            return String(format: "%.1fk", Double(count) / 1_000)
        } else {
            return String(count)
        }
    }

    // rating helper removed – no longer needed

    // MARK: - Play Status Helper
    private func getPlayStatus(for song: Song) -> (text: String, color: Color) {
        guard let playedAt = song.playedAt else {
            return ("Played recently", .blue)
        }
        
        let now = Date()
        let timeInterval = now.timeIntervalSince(playedAt)
        
        let minutes = Int(timeInterval / 60)
        let hours = minutes / 60
        let days = hours / 24
        
        if minutes < 4 {
            return ("Now Playing", .green)
        } else if days > 0 {
            return ("Played \(days) day\(days == 1 ? "" : "s") ago", .blue)
        } else if hours > 0 {
            return ("Played \(hours) hour\(hours == 1 ? "" : "s") ago", .blue)
        } else {
            return ("Played \(minutes) minute\(minutes == 1 ? "" : "s") ago", .blue)
        }
    }
}

struct TastemakerCardView_Previews: PreviewProvider {
    static var previews: some View {
        TastemakerCardView(tastemaker: Tastemaker(profile: Profile(id: "1", username: "taylorswift", display_name: "Taylor Swift", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: "Taylor Swift", provider: nil, password: nil, tastemaker: true), lastListenedSong: nil, latestDiscovery: nil))
            .previewLayout(.sizeThatFits)
    }
} 
