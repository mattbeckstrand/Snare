import SwiftUI

struct UserRowView: View {
    let user: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isLoadingRelationship = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Profile image
            ProfileAvatar(avatarUrl: user.avatar_url, size: 54)
            
            // User info
            VStack(alignment: .leading, spacing: 2) {
                Text(user.display_name ?? user.username ?? "Unknown")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if let username = user.username {
                    Text(username)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            // Following button
            relationshipButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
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
    private var relationshipButton: some View {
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
    
    private func followUser() async {
        guard let userId = UUID(uuidString: user.id) else { 
            return 
        }
        
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.follow(userId: userId)
            
            if let newStatus = try? await RelationshipService.shared.getRelationshipStatus(for: userId) {
                await MainActor.run {
                    self.relationshipStatus = newStatus
                }
            }
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: user.id) else { return }
        
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            await MainActor.run {
                self.relationshipStatus = .notFollowing
                self.isLoadingRelationship = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
}
