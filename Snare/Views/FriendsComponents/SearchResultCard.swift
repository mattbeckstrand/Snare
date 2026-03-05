import SwiftUI

// MARK: - Search Result Card (extracted from FriendsView)
struct SearchResultCard: View {
    let profile: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var isLoadingRelationship = false
    @State private var buttonScale: CGFloat = 1.0
    @State private var currentFollowTask: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 12) {
            ProfileAvatar(avatarUrl: profile.avatar_url, size: 54)

            VStack(alignment: .leading, spacing: 2) {
                Text(profile.display_name ?? profile.username ?? "Unknown")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)

                if let username = profile.username {
                    Text(username)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            followButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onAppear {
            Task {
                await loadRelationshipStatus()
            }
        }
    }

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
        guard let userId = UUID(uuidString: profile.id) else { return }

        await MainActor.run {
            isProcessingFollow = true
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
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
        guard let userId = UUID(uuidString: profile.id) else { return }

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
