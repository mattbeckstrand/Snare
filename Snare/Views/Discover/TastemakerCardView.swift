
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
    @State private var discoveryCount: Int? = nil
    // Navigation helpers
    @State private var showProfile = false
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
            
            // Bio Description
            if let bio = tastemaker.profile.bio, !bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(bio)
                    .appTextStyle(.caption)
                    .foregroundColor(Color.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }
            

            
            // Simplified Stats at Bottom
            HStack(spacing: 20) {
                VStack(alignment: .center, spacing: 2) {
                    Text(formattedFollowerCount)
                        .appTextStyle(.caption)
                        .foregroundColor(Color.primary)
                        .fontWeight(.medium)
                    Text("followers")
                        .appTextStyle(.footnote)
                        .foregroundColor(Color.secondary)
                }
                
                VStack(alignment: .center, spacing: 2) {
                    Text(discoveryCount != nil ? String(discoveryCount!) : "—")
                        .appTextStyle(.caption)
                        .foregroundColor(Color.primary)
                        .fontWeight(.medium)
                    Text("discoveries")
                        .appTextStyle(.footnote)
                        .foregroundColor(Color.secondary)
                }
                
                VStack(alignment: .center, spacing: 2) {
                    Text(reviewCount != nil ? String(reviewCount!) : "—")
                        .appTextStyle(.caption)
                        .foregroundColor(Color.primary)
                        .fontWeight(.medium)
                    Text("reviews")
                        .appTextStyle(.footnote)
                        .foregroundColor(Color.secondary)
                }
                
                Spacer()
            }
            .padding(.top, 8)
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
        .onAppear {
            // Use preloaded status if available, otherwise load from API
            if let preloadedStatus = preloadedRelationshipStatus {
                relationshipStatus = preloadedStatus
            } else {
                loadRelationshipStatus()
            }
            loadReviewCount()
            loadDiscoveryCount()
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
        case .hasPendingRequest: return "Pending"
        }
    }

    private var followButtonColor: Color {
        switch relationshipStatus {
        case .following, .pending, .hasPendingRequest: return Color.gray
        case .notFollowing: return Color.purple
        case .isSelf: return Color.gray.opacity(0.6)
        }
    }

    private var shouldShowFollowButton: Bool {
        switch relationshipStatus {
        case .notFollowing, .pending, .hasPendingRequest:
            return true
        case .following, .isSelf:
            return false
        }
    }

    private func handleFollowAction() {
        guard !isProcessingFollow,
              let targetUUID = UUID(uuidString: tastemaker.profile.id) else { return }

        print("🔍 [TastemakerCardView] handleFollowAction called for profile: \(tastemaker.profile.id)")

        let originalStatus = relationshipStatus
        isProcessingFollow = true

        Task {
            do {
                switch relationshipStatus {
                case .following, .pending, .hasPendingRequest:
                    // Unfollow action
                    try await RelationshipService.shared.unfollow(userId: targetUUID)
                    await MainActor.run {
                        withAnimation {
                            relationshipStatus = .notFollowing
                        }
                    }
                case .notFollowing:
                    // Follow action - get current user's privacy setting
                    let currentUserId = try await RelationshipService.shared.client.auth.user().id
                    let currentUserProfile: [Profile] = try await RelationshipService.shared.client
                        .from("profiles")
                        .select()
                        .eq("id", value: currentUserId.uuidString)
                        .limit(1)
                        .execute()
                        .value
                    
                    let isPrivate = currentUserProfile.first?.privacy_settings?.is_private_account ?? false
                    print("🔍 [TastemakerCardView] Current user privacy setting: \(isPrivate)")
                    
                    try await RelationshipService.shared.follow(userId: targetUUID, isPrivate: isPrivate)
                    
                    // The relationship status will be determined by the RelationshipService based on target user's privacy
                    let relationshipStatus = try await RelationshipService.shared.getRelationshipStatus(for: targetUUID)
                    
                    await MainActor.run {
                        withAnimation {
                            self.relationshipStatus = relationshipStatus
                        }
                    }
                case .isSelf:
                    break // No-op for self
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
    
    private func loadDiscoveryCount() {
        Task {
            do {
                let discoveries = try await DiscoveryService.shared.fetchDiscoveriesForUser(userId: tastemaker.profile.id, limit: 1000, offset: 0)
                await MainActor.run {
                    discoveryCount = discoveries.count
                }
            } catch {
                await MainActor.run {
                    discoveryCount = nil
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
}

struct TastemakerCardView_Previews: PreviewProvider {
    static var previews: some View {
        TastemakerCardView(tastemaker: Tastemaker(profile: Profile(id: "1", username: "taylorswift", display_name: "Taylor Swift", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: "Taylor Swift", provider: nil, password: nil, tastemaker: true), lastListenedSong: nil, latestDiscovery: nil))
            .previewLayout(.sizeThatFits)
    }
} 
