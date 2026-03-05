import SwiftUI

// MARK: - Following User Card (extracted from FriendsView)
struct FollowingUserCard: View {
    let profile: Profile
    let onTap: () -> Void

    @State private var relationshipStatus: RelationshipStatus = .following
    @State private var isProcessingUnfollow = false
    @State private var isLoadingRelationship = false
    @State private var buttonScale: CGFloat = 1.0

    var body: some View {
        Button(action: onTap) {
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

                    if profile.tastemaker == true {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundColor(.orange)

                            Text("Tastemaker")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.orange)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.1))
                        .cornerRadius(6)
                    }
                }

                Spacer()

                unfollowButton
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            Task {
                await loadRelationshipStatus()
            }
        }
    }

    @ViewBuilder
    private var unfollowButton: some View {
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
                    Text("Unfollow")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(8)
                }
                .disabled(isProcessingUnfollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.snareLikeToggle, value: buttonScale)

            case .notFollowing:
                Button(action: {
                    Task { await followUser() }
                }) {
                    Text("Follow")
                        .appTextStyle(.secondary)
                        .foregroundColor(.white)
                        .frame(width: 88, height: 32)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                .disabled(isProcessingUnfollow)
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
                self.relationshipStatus = .following
                self.isLoadingRelationship = false
            }
        }
    }

    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }

        await MainActor.run {
            isProcessingUnfollow = true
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
                    self.isProcessingUnfollow = false
                    withAnimation(.snareLikeToggle) {
                        buttonScale = 1.0
                    }
                    FriendsViewModel.shared.removeFollowingPerson(withId: self.profile.id)
                }

            } catch {
                await MainActor.run {
                    self.relationshipStatus = .following
                    self.isProcessingUnfollow = false
                    withAnimation(.snareLikeToggle) {
                        buttonScale = 1.0
                    }
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }

    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }

        await MainActor.run {
            isProcessingUnfollow = true
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            self.relationshipStatus = isPrivate ? .pending : .following
        }

        withAnimation(.snareLikeToggle) {
            buttonScale = 0.95
        }

        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()

        Task.detached(priority: .userInitiated) {
            do {
                try await RelationshipService.shared.follow(userId: userId)

                await MainActor.run {
                    self.isProcessingUnfollow = false
                    withAnimation(.snareLikeToggle) {
                        buttonScale = 1.0
                    }
                }

            } catch {
                await MainActor.run {
                    self.relationshipStatus = .notFollowing
                    self.isProcessingUnfollow = false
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
