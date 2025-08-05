import SwiftUI

struct EnhancedPersonCard: View {
    let recommendedPerson: RecommendedPerson
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var isLoadingRelationship = false
    @State private var recentActivity: String?
    @State private var hasLoadedInitialData = false
    @State private var buttonScale: CGFloat = 1.0
    
    private var profile: Profile {
        recommendedPerson.profile
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // Profile Avatar
            ProfileAvatar(avatarUrl: profile.avatar_url, size: 60)
                .overlay(
                    RoundedRectangle(cornerRadius: 30)
                        .stroke(Color(.systemGray5), lineWidth: 1)
                )
            
            // User Info & Context
            userInfoSection
            
            Spacer(minLength: 8)
            
            // Follow Button
            followButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        .onAppear {
            if !hasLoadedInitialData {
                Task {
                    await loadInitialData()
                }
            }
        }
    }
    
    // MARK: - User Info Section
    private var userInfoSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Name and username
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName ?? profile.username ?? "Unknown")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if let username = profile.username {
                    Text("@\(username)")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            // Context with icon
            HStack(spacing: 6) {
                Image(systemName: recommendedPerson.context.icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.blue)
                
                Text(recommendedPerson.contextDetails)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.blue)
                    .lineLimit(1)
            }
            
            // Recent activity or bio
            if let activity = recentActivity {
                Text(activity)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            } else if let bio = profile.bio, !bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(bio)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }
        }
    }
    
    // MARK: - Follow Button
    @ViewBuilder
    private var followButton: some View {
        if isLoadingRelationship {
            ProgressView()
                .scaleEffect(0.8)
                .frame(width: 84, height: 36)
        } else {
            switch relationshipStatus {
            case .following:
                Button(action: { 
                    Task { await unfollowUser() }
                }) {
                    Text("Following")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 84, height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(18)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: buttonScale)
                
            case .notFollowing:
                Button(action: { 
                    Task { await followUser() }
                }) {
                    Text("Follow")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 84, height: 36)
                        .background(Color.blue)
                        .cornerRadius(18)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: buttonScale)
                
            case .pending:
                Button(action: {}) {
                    Text("Requested")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 84, height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(18)
                }
                .disabled(true)
                
            case .isSelf:
                EmptyView()
                
            case .hasPendingRequest:
                Button(action: {}) {
                    Text("Requested")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 84, height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(18)
                }
                .disabled(true)
            }
        }
    }
    
    // MARK: - Data Loading
    
    private func loadInitialData() async {
        hasLoadedInitialData = true
        
        // Load relationship status and recent activity concurrently
        async let relationshipTask = loadRelationshipStatus()
        async let activityTask = loadRecentActivity()
        
        await (relationshipTask, activityTask)
    }
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        await MainActor.run {
            isLoadingRelationship = true
        }
        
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
        // Only load recent activity for certain contexts to improve performance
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
    
    // MARK: - Actions
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // Immediately update UI for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            self.relationshipStatus = isPrivate ? .pending : .following
        }
        
        // Animate button press
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            buttonScale = 0.95
        }
        
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        do {
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            try await RelationshipService.shared.follow(userId: userId, isPrivate: isPrivate)
            
            await MainActor.run {
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Success haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.success)
            }
        } catch {
            await MainActor.run {
                // Revert the UI change if the API call failed
                self.relationshipStatus = .notFollowing
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Error haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.error)
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // Immediately update UI for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            self.relationshipStatus = .notFollowing
        }
        
        // Animate button press
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            buttonScale = 0.95
        }
        
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            await MainActor.run {
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Success haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.success)
            }
        } catch {
            await MainActor.run {
                // Revert the UI change if the API call failed
                self.relationshipStatus = .following
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Error haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.error)
            }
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