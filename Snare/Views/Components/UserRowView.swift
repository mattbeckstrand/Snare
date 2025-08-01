import SwiftUI

struct UserRowView: View {
    let user: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    
    var body: some View {
        HStack(spacing: 12) {
            if let userID = UUID(uuidString: user.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar.small(avatarUrl: user.avatar_url)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                ProfileAvatar.small(avatarUrl: user.avatar_url)
            }
            
            VStack(alignment: .leading) {
                Text(user.display_name ?? user.username ?? "Unknown")
                    .font(.headline)
                Text(user.username ?? "")
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            relationshipStatusButton
        }
        .onAppear {
            Task {
                do {
                    let status = try await RelationshipService.shared.getRelationshipStatus(for: UUID(uuidString: user.id)!)
                    await MainActor.run {
                        self.relationshipStatus = status
                    }
                } catch {
                    // Error handling
                }
            }
        }
    }
    
    @ViewBuilder
    private var relationshipStatusButton: some View {
        switch relationshipStatus {
        case .following:
            Button("Following") {
                Task {
                    do {
                        try await RelationshipService.shared.unfollow(userId: UUID(uuidString: user.id)!)
                        self.relationshipStatus = .notFollowing
                    } catch {
                        // Error handling
                    }
                }
            }
            .buttonStyle(.bordered)
            .tint(.gray)
        case .notFollowing:
            Button("Follow") {
                Task {
                    do {
                        // Default to public if privacy settings are missing
                        let isPrivate = user.privacy_settings?.is_private_account ?? false
                        try await RelationshipService.shared.follow(userId: UUID(uuidString: user.id)!, isPrivate: isPrivate)
                        self.relationshipStatus = isPrivate ? .pending : .following
                    } catch {
                        // Error handling
                    }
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
} 