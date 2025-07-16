
import SwiftUI

// Needed for playing songs and managing follow state
// MusicServiceManager is used to trigger playback, RelationshipService provides follow/unfollow helpers.
// No additional frameworks required.

struct AdaptiveColors {
    static let cardBackground = Color("CardBackground", bundle: nil)
}

struct TastemakerCardView: View {
    let tastemaker: Tastemaker
    // Removed unused songToPreview state
    // Relationship state for follow button
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var reviewCount: Int? = nil

    // Navigation helpers
    @State private var showProfile = false
    @State private var selectedSongForDetail: Song?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Hidden NavigationLink for programmatic navigation (moved out of HStack to avoid extra spacing)
            NavigationLink(destination: destinationProfileView, isActive: $showProfile) { EmptyView() }.hidden()

            // Header
            HStack(alignment: .top, spacing: 12) {
                // Avatar + name navigate to profile
                Button(action: { showProfile = true }) {
                    ProfileAvatar(avatarUrl: tastemaker.profile.avatar_url, size: 54)
                }
                .buttonStyle(PlainButtonStyle())

                VStack(alignment: .leading, spacing: 4) {
                    // Name with badges
                    HStack(alignment: .center, spacing: 4) {
                        Button(action: { showProfile = true }) {
                            Text(tastemaker.profile.displayName ?? tastemaker.profile.username ?? "Tastemaker")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundColor(Color.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .layoutPriority(1)
                                .fixedSize(horizontal: false, vertical: true)
                                .minimumScaleFactor(0.8)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.blue)

                        // Crown badge removed per new design
                    }

                    // Metrics: Followers and Reviews
                    HStack(spacing: 12) {
                        VStack(alignment: .center, spacing: 0) {
                            Text(formattedFollowerCount)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundColor(Color.secondary)
                            Text("followers")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundColor(Color.secondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        VStack(alignment: .center, spacing: 0) {
                            Text(reviewCount != nil ? String(reviewCount!) : "—")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundColor(Color.secondary)
                            Text("reviews")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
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
                            .font(.system(size: 13, weight: .bold, design: .rounded))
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
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(status.color)
                    }
                    
                    HStack(spacing: 12) {
                        MusicArtworkView(song: song)
                            .frame(width: 48, height: 48)
                            .cornerRadius(8)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title.prefix(25))
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(Color.primary)
                            Text(song.artist)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundColor(Color.secondary)
                        }
                        Spacer()
                        Button(action: {
                            Task {
                                _ = try? await MusicServiceManager.shared.playSong(song)
                            }
                        }) {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.purple)
                        }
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
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.purple)
                        Text(discovery.createdAt.smartTimeAgoDisplay())
                            .font(.system(size: 12, weight: .medium, design: .rounded))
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
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(Color.primary)
                            Text(discovery.artist ?? "Unknown")
                                .font(.system(size: 12, design: .rounded))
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
            loadRelationshipStatus()
            loadReviewCount()
        }
    }

    // MARK: - Helpers

    private var destinationProfileView: some View {
        // Safely unwrap UUID – fallback blank view if invalid
        if let uuid = UUID(uuidString: tastemaker.profile.id) {
            return AnyView(UserProfileView(userID: uuid, showCustomNavBar: false))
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

        isProcessingFollow = true

        Task {
            do {
                switch relationshipStatus {
                case .following, .pending:
                    try await RelationshipService.shared.unfollow(userId: targetUUID)
                    relationshipStatus = .notFollowing
                case .notFollowing:
                    let isPrivate = tastemaker.profile.privacy_settings?.is_private_account ?? false
                    try await RelationshipService.shared.follow(userId: targetUUID, isPrivate: isPrivate)
                    relationshipStatus = isPrivate ? .pending : .following
                case .isSelf:
                    break
                }
            } catch {
                // Basic error handling – could be expanded with alerts
                print("Follow action error: \(error.localizedDescription)")
            }
            isProcessingFollow = false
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
        
        let minutesAgo = Calendar.current.dateComponents([.minute], from: playedAt, to: Date()).minute ?? 0
        if minutesAgo < 4 {
            return ("Now Playing", .green)
        } else {
            return ("Played \(minutesAgo)m ago", .blue)
        }
    }
}

struct TastemakerCardView_Previews: PreviewProvider {
    static var previews: some View {
        TastemakerCardView(tastemaker: Tastemaker(profile: Profile(id: "1", username: "taylorswift", display_name: "Taylor Swift", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: "Taylor Swift", provider: nil, password: nil, tastemaker: true), lastListenedSong: nil, latestDiscovery: nil))
            .previewLayout(.sizeThatFits)
    }
} 
