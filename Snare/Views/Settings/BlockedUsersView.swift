import SwiftUI

struct BlockedUsersView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var blockService = BlockService.shared
    @State private var blockedUsers: [Profile] = []
    @State private var isLoading = true
    @State private var error: String?
    @State private var showingUnblockAlert = false
    @State private var userToUnblock: Profile?
    
    var body: some View {
        List {
            if isLoading {
                HStack {
                    Spacer()
                    ProgressView()
                        .padding()
                    Spacer()
                }
            } else if let error = error {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundColor(.orange)
                        Text("Error loading blocked users")
                            .font(.headline)
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                    Spacer()
                }
            } else if blockedUsers.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 16) {
                        Image(systemName: "person.slash")
                            .font(.system(size: 50))
                            .foregroundColor(.secondary)
                        
                        VStack(spacing: 8) {
                            Text("No Blocked Users")
                                .font(.headline)
                                .foregroundColor(.primary)
                            
                            Text("Users you block won't be able to see your profile or interact with you")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding()
                    Spacer()
                }
            } else {
                ForEach(blockedUsers, id: \.id) { user in
                    BlockedUserRow(
                        user: user,
                        onUnblock: {
                            userToUnblock = user
                            showingUnblockAlert = true
                        }
                    )
                }
            }
        }
        .navigationTitle("Blocked Users")
        .navigationBarTitleDisplayMode(.large)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .refreshable {
            await loadBlockedUsers()
        }
        .alert("Unblock User", isPresented: $showingUnblockAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Unblock", role: .destructive) {
                if let user = userToUnblock {
                    Task {
                        await unblockUser(user)
                    }
                }
            }
        } message: {
            if let user = userToUnblock {
                Text("Are you sure you want to unblock @\(user.username ?? "unknown")? They will be able to see your profile and interact with you again.")
            }
        }
        .onAppear {
            Task {
                await loadBlockedUsers()
            }
        }
    }
    
    private func loadBlockedUsers() async {
        guard let currentUserId = authViewModel.user?.id,
              let userId = UUID(uuidString: currentUserId) else {
            error = "Unable to identify current user"
            isLoading = false
            return
        }
        
        isLoading = true
        error = nil
        
        do {
            blockedUsers = try await blockService.getBlockedUsers(for: userId)
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    private func unblockUser(_ user: Profile) async {
        guard let currentUserId = authViewModel.user?.id,
              let blockerId = UUID(uuidString: currentUserId),
              let blockedId = UUID(uuidString: user.id) else {
            return
        }
        
        do {
            try await blockService.unblockUser(blockerId: blockerId, blockedId: blockedId)
            // Remove from local array
            blockedUsers.removeAll { $0.id == user.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct BlockedUserRow: View {
    let user: Profile
    let onUnblock: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            // Profile Avatar
            ProfileAvatar.small(avatarUrl: user.avatar_url)
                .frame(width: 40, height: 40)
                .clipShape(Circle())
            
            // User Info
            VStack(alignment: .leading, spacing: 2) {
                Text(user.displayName ?? user.username ?? "Unknown")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                
                if let username = user.username {
                    Text("@\(username)")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // Unblock Button
            Button(action: onUnblock) {
                Text("Unblock")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.blue.opacity(0.1))
                    )
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        BlockedUsersView()
            .environmentObject(AuthViewModel())
    }
} 