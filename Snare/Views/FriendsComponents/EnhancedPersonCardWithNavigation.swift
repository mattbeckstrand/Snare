import SwiftUI

// MARK: - Enhanced Person Card with Navigation (extracted from FriendsView)
struct EnhancedPersonCardWithNavigation: View {
    let recommendedPerson: RecommendedPerson

    var body: some View {
        if let userID = UUID(uuidString: recommendedPerson.profile.id) {
            Button(action: {
                NotificationCenter.default.post(
                    name: NSNotification.Name("NavigateToProfile"),
                    object: nil,
                    userInfo: ["userId": userID]
                )
            }) {
                cardContent
            }
            .buttonStyle(PlainButtonStyle())
        } else {
            cardContent
        }
    }

    private var cardContent: some View {
        HStack(spacing: 12) {
            ProfileAvatar(avatarUrl: recommendedPerson.profile.avatar_url, size: 54)

            userInfoSection

            Spacer()

            followButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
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
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(recommendedPerson.profile.displayName ?? recommendedPerson.profile.username ?? "Unknown")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                if let username = recommendedPerson.profile.username {
                    Text("@\(username)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: - Follow Button
    @ViewBuilder
    private var followButton: some View {
        if isLoadingRelationship {
            ProgressView()
                .scaleEffect(0.8)
                .frame(width: 88, height: 32)
        } else {
            switch relationshipStatus {
            case .following:
                Button(action: {
                    Task { await unfollowUser() }
                }) {
                    Text("Following")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(8)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.snareLikeToggle, value: buttonScale)

            case .notFollowing:
                Button(action: {
                    Task { await handleFollowAction() }
                }) {
                    Text("Follow")
                        .appTextStyle(.secondary)
                        .foregroundColor(.white)
                        .frame(width: 88, height: 32)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.snareLikeToggle, value: buttonScale)

            case .pending:
                Button(action: {}) {
                    Text("Requested")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(8)
                }
                .disabled(true)

            case .isSelf:
                EmptyView()

            case .hasPendingRequest:
                Button(action: {}) {
                    Text("Requested")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(8)
                }
                .disabled(true)
            }
        }
    }

    // MARK: - State Variables
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var isLoadingRelationship = false
    @State private var recentActivity: String?
    @State private var hasLoadedInitialData = false
    @State private var buttonScale: CGFloat = 1.0
    @State private var currentFollowTask: Task<Void, Never>?

    // MARK: - Data Loading

    private func loadInitialData() async {
        hasLoadedInitialData = true

        async let relationshipTask = loadRelationshipStatus()
        async let activityTask = loadRecentActivity()

        await (relationshipTask, activityTask)
    }

    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: recommendedPerson.profile.id) else { return }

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
            let song = try await ListeningHistoryService.shared.fetchLastListenedSong(for: recommendedPerson.profile.id)
            await MainActor.run {
                if let song = song {
                    self.recentActivity = "Recently played: \(song.title)"
                }
            }
        } catch {
        }
    }

    private func loadRecentReview() async {
        do {
            let reviews = try await UnifiedReviewService.shared.fetchUserReviewsExcludingDiscoveries(
                userId: recommendedPerson.profile.id,
                limit: 1,
                offset: 0
            )
            await MainActor.run {
                if let review = reviews.first {
                    self.recentActivity = "Recently reviewed: \(review.title ?? "Unknown")"
                }
            }
        } catch {
        }
    }

    // MARK: - Actions

    private func handleFollowAction() async {
        if isProcessingFollow {
            await cancelFollowRequest()
            return
        }
        await followUser()
    }

    private func cancelFollowRequest() async {
        currentFollowTask?.cancel()

        await MainActor.run {
            isProcessingFollow = false
            relationshipStatus = .notFollowing
            withAnimation(.snareLikeToggle) {
                buttonScale = 1.0
            }
        }

        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
    }

    private func followUser() async {
        guard let userId = UUID(uuidString: recommendedPerson.profile.id) else { return }

        await MainActor.run {
            isProcessingFollow = true
            let isPrivate = recommendedPerson.profile.privacy_settings?.is_private_account ?? false
            self.relationshipStatus = isPrivate ? .pending : .following
        }

        withAnimation(.snareLikeToggle) {
            buttonScale = 0.95
        }

        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()

        currentFollowTask = Task.detached(priority: .userInitiated) {
            do {
                try await RelationshipService.shared.follow(userId: userId)

                if Task.isCancelled { return }

                await MainActor.run {
                    self.isProcessingFollow = false
                    withAnimation(.snareLikeToggle) {
                        buttonScale = 1.0
                    }
                }

            } catch {
                if Task.isCancelled { return }

                await MainActor.run {
                    self.relationshipStatus = .notFollowing
                    self.isProcessingFollow = false
                    withAnimation(.snareLikeToggle) {
                        buttonScale = 1.0
                    }
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }

    private func unfollowUser() async {
        guard let userId = UUID(uuidString: recommendedPerson.profile.id) else { return }

        await MainActor.run {
            isProcessingFollow = true
            self.relationshipStatus = .notFollowing
        }

        withAnimation(.snareLikeToggle) {
            buttonScale = 0.95
        }

        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()

        Task.detached(priority: .userInitiated) {
            do {
                try await RelationshipService.shared.unfollow(userId: userId)

                await MainActor.run {
                    self.isProcessingFollow = false
                    withAnimation(.snareLikeToggle) {
                        buttonScale = 1.0
                    }
                }

            } catch {
                await MainActor.run {
                    self.relationshipStatus = .following
                    self.isProcessingFollow = false
                    withAnimation(.snareLikeToggle) {
                        buttonScale = 1.0
                    }
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }
}
