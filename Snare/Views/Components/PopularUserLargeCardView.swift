import SwiftUI

struct PopularUserLargeCardView: View {
    let profile: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                if let userID = UUID(uuidString: profile.id) {
                    NavigationLink(destination: UserProfileView(userID: userID)) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 54)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar(avatarUrl: profile.avatar_url, size: 54)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(profile.displayName ?? profile.username ?? "User")
                        .font(.headline)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let count = profile.followerCount {
                        Text("\(count) followers")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()

                followButton
            }
        }
        .padding(20)
        .frame(width: 330)
        .background(Color(colorScheme == .light ? UIColor.secondarySystemBackground : UIColor(red: 0.1, green: 0.1, blue: 0.16, alpha: 1)))
        .cornerRadius(20)
        .shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 3)
        .onAppear {
            Task {
                await fetchRelationshipStatus()
            }
        }
    }

    private var followButton: some View {
        Group {
            switch relationshipStatus {
            case .following:
                Button("Following") {
                    Task {
                        await toggleFollow()
                    }
                }
                .buttonStyle(.bordered)
                .tint(.gray)
            case .notFollowing:
                Button("Follow") {
                    Task {
                        await toggleFollow()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
            case .isSelf:
                EmptyView()
            case .pending:
                Button("Pending") { }
                    .buttonStyle(.bordered)
                    .tint(.gray)
                    .disabled(true)
            case .hasPendingRequest:
                Button("Pending") { }
                    .buttonStyle(.bordered)
                    .tint(.gray)
                    .disabled(true)
            }
        }
        .disabled(isProcessingFollow)
    }

    private func fetchRelationshipStatus() async {
        guard let uuid = UUID(uuidString: profile.id) else { return }
        do {
            let status = try await RelationshipService.shared.getRelationshipStatus(for: uuid)
            await MainActor.run {
                relationshipStatus = status
            }
        } catch {
            // Ignore errors
        }
    }

    private func toggleFollow() async {
        guard let uuid = UUID(uuidString: profile.id) else { return }
        isProcessingFollow = true
        defer { isProcessingFollow = false }

        do {
            switch relationshipStatus {
            case .following:
                try await RelationshipService.shared.unfollow(userId: uuid)
                relationshipStatus = .notFollowing
            case .notFollowing:
                let isPrivate = profile.privacy_settings?.is_private_account ?? false
                try await RelationshipService.shared.follow(userId: uuid, isPrivate: isPrivate)
                relationshipStatus = isPrivate ? .pending : .following
            case .pending, .hasPendingRequest, .isSelf:
                break
            }
        } catch {
            // Handle error if desired
        }
    }
}

#Preview {
    PopularUserLargeCardView(profile: Profile(id: UUID().uuidString, username: "musicfan", display_name: "Music Fan", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: nil, provider: nil, password: nil))
} 