import SwiftUI

struct EnhancedPersonCard: View {
    let recommendedPerson: RecommendedPerson
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var isLoadingRelationship = false
    @State private var recentActivity: String?
    
    private var profile: Profile {
        recommendedPerson.profile
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Profile Avatar
            if let userID = UUID(uuidString: profile.id) {
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                    ProfileAvatar(avatarUrl: profile.avatar_url, size: 56)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 56)
            }
            
            // User Info & Context
            VStack(alignment: .leading, spacing: 4) {
                // Name and username
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.displayName ?? profile.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if let username = profile.username {
                        Text("@\(username)")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                // Context with icon
                HStack(spacing: 4) {
                    Image(systemName: recommendedPerson.context.icon)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.blue)
                    
                    Text(recommendedPerson.contextDetails)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.blue)
                        .lineLimit(1)
                }
                
                // Recent activity or bio
                if let activity = recentActivity {
                    Text(activity)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let bio = profile.bio, !bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(bio)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }
            
            Spacer()
            
            // Follow Button
            followButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.systemBackground))
        .onAppear {
            Task {
                await loadRelationshipStatus()
                await loadRecentActivity()
            }
        }
    }
    
    @ViewBuilder
    private var followButton: some View {
        if isLoadingRelationship {
            ProgressView()
                .scaleEffect(0.8)
                .frame(width: 80, height:32)
        } else {
            switch relationshipStatus {
            case .following:
                Button(action: { 
                    Task { await unfollowUser() }
                }) {
                    Text("Following")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 80, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(16)
                }
                .disabled(isProcessingFollow)
                
            case .notFollowing:
                Button(action: { 
                    Task { await followUser() }
                }) {
                    Text("Follow")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 80, height: 32)
                        .background(Color.blue)
                        .cornerRadius(16)
                }
                .disabled(isProcessingFollow)
                
            case .pending:
                Button(action: {}) {
                    Text("Requested")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 80, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(16)
                }
                .disabled(true)
                
            case .isSelf:
                EmptyView()
                
            case .hasPendingRequest:
                Button(action: {}) {
                    Text("Requested")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 80, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(16)
                }
                .disabled(true)
            }
        }
    }
    
    // MARK: - Actions
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        isLoadingRelationship = true
        
        do {
            let status = try await RelationshipService.shared.getRelationshipStatus(for: userId)
            await MainActor.run {
                self.relationshipStatus = status
                self.isLoadingRelationship = false
            }
        } catch {
            await MainActor.run {
                self.relationshipStatus = .notFollowing
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func loadRecentActivity() async {
        // Load recent activity based on context
        switch recommendedPerson.context {
        case .recentlyActive:
            await loadLastListenedSong()
        case .popularCurator:
            await loadRecentReview()
        default:
            break
        }
    }
    
    private func loadLastListenedSong() async {
        do {
            let song = try await ListeningHistoryService.shared.fetchLastListenedSong(for: profile.id)
            await MainActor.run {
                if let song = song {
                    self.recentActivity = "Recently played: \(song.title)"
                }
            }
        } catch {
            // Ignore errors for recent activity
        }
    }
    
    private func loadRecentReview() async {
        do {
            let reviews = try await UnifiedReviewService.shared.fetchUserReviewsExcludingDiscoveries(
                userId: profile.id, 
                limit: 1, 
                offset: 0
            )
            await MainActor.run {
                if let review = reviews.first {
                    self.recentActivity = "Recently reviewed: \(review.title ?? "Unknown")"
                }
            }
        } catch {
            // Ignore errors for recent activity
        }
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        await MainActor.run {
            isProcessingFollow = true
        }
        
        do {
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            try await RelationshipService.shared.follow(userId: userId, isPrivate: isPrivate)
            
            await MainActor.run {
                self.relationshipStatus = isPrivate ? .pending : .following
                self.isProcessingFollow = false
                
                // Remove from recommendations
                FriendsViewModel.shared.removeRecommendedPerson(withId: profile.id)
            }
        } catch {
            await MainActor.run {
                self.isProcessingFollow = false
            }
            print("❌ Error following user: \(error)")
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        await MainActor.run {
            isProcessingFollow = true
        }
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            await MainActor.run {
                self.relationshipStatus = .notFollowing
                self.isProcessingFollow = false
            }
        } catch {
            await MainActor.run {
                self.isProcessingFollow = false
            }
            print("❌ Error unfollowing user: \(error)")
        }
    }
}

#Preview {
    let sampleProfile = Profile(
        id: "123",
        username: "johndoe",
        first_name: "John",
        last_name: "Doe",
        avatar_url: nil,
        bio: "Music lover and curator",
        created_at: nil,
        theme_preference: nil,
        notification_settings: nil,
        privacy_settings: nil,
        website_links: nil,
        name: nil,
        provider: nil,
        password: nil
    )
    
    let sampleRecommendation = RecommendedPerson(
        profile: sampleProfile,
        context: .popularCurator,
        contextDetails: "2.5k followers"
    )
    
    return EnhancedPersonCard(recommendedPerson: sampleRecommendation)
        .padding()
}