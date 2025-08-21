import SwiftUI

struct SuggestedFriendsListView: View {
    let profiles: [Profile]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(profiles) { profile in
                        SuggestedFriendCard(profile: profile)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("People You May Know")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

struct SuggestedFriendCard: View {
    let profile: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var reviewCount: Int? = nil
    @State private var lastListenedSong: Song? = nil
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with avatar, name, and follow button
            HStack(alignment: .top, spacing: 12) {
                // Avatar
                if let userID = UUID(uuidString: profile.id) {
                    NavigationLink(destination: UserProfileView(userID: userID, showCustomNavBar: true)) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 60)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar(avatarUrl: profile.avatar_url, size: 60)
                }
                
                // User info
                VStack(alignment: .leading, spacing: 6) {
                    // Name and username
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.displayName ?? profile.username ?? "Unknown")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        
                        if let username = profile.username {
                            Text("@\(username)")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    // Stats row
                    HStack(spacing: 16) {
                        // Follower count
                        VStack(alignment: .leading, spacing: 2) {
                            Text(formattedFollowerCount)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("followers")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        // Review count
                        VStack(alignment: .leading, spacing: 2) {
                            Text(reviewCount != nil ? String(reviewCount!) : "—")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("reviews")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        // Bio preview if available
                        if let bio = profile.bio, !bio.isEmpty {
                            Text(bio.prefix(30) + (bio.count > 30 ? "..." : ""))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                
                Spacer()
                
                // Follow button
                if shouldShowFollowButton {
                    Button(action: handleFollowAction) {
                        Text(followButtonTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(followButtonColor)
                            .cornerRadius(20)
                    }
                    .disabled(isProcessingFollow)
                }
            }
            
            // Recent activity section
            if let song = lastListenedSong {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "headphones")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.blue)
                        Text("Recently played")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.blue)
                        Spacer()
                    }
                    
                    HStack(spacing: 12) {
                        // Song artwork
                        if let artworkURL = song.artworkURL {
                            AsyncImage(url: artworkURL) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Rectangle()
                                    .fill(Color(.systemGray5))
                                    .overlay(
                                        Image(systemName: "music.note")
                                            .foregroundColor(.secondary)
                                    )
                            }
                            .frame(width: 48, height: 48)
                            .cornerRadius(8)
                        } else {
                            Rectangle()
                                .fill(Color(.systemGray5))
                                .frame(width: 48, height: 48)
                                .cornerRadius(8)
                                .overlay(
                                    Image(systemName: "music.note")
                                        .foregroundColor(.secondary)
                                )
                        }
                        
                        // Song info
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Text(song.artist)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        
                        Spacer()
                    }
                    .padding(12)
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 2)
        )
        .onAppear {
            loadRelationshipStatus()
            loadReviewCount()
            loadLastListenedSong()
        }
    }
    
    // MARK: - Helper Methods
    
    private var followButtonTitle: String {
        switch relationshipStatus {
        case .following: return "Following"
        case .pending: return "Pending"
        case .notFollowing: return "Follow"
        case .isSelf: return "You"
        case .hasPendingRequest: return "Pending"
        }
    }
    
    private var followButtonColor: Color {
        switch relationshipStatus {
        case .following, .pending, .hasPendingRequest: return Color(.systemGray4)
        case .notFollowing: return Color.blue
        case .isSelf: return Color(.systemGray4)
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
    
    private var formattedFollowerCount: String {
        let count = profile.followerCount ?? 0
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else if count >= 1_000 {
            return String(format: "%.1fk", Double(count) / 1_000)
        } else {
            return String(count)
        }
    }
    
    private func handleFollowAction() {
        guard !isProcessingFollow,
              let targetUUID = UUID(uuidString: profile.id) else { return }
        
        isProcessingFollow = true
        
        Task {
            do {
                switch relationshipStatus {
                case .following, .pending, .hasPendingRequest:
                    try await RelationshipService.shared.unfollow(userId: targetUUID)
                    relationshipStatus = .notFollowing
                case .notFollowing:
                    try await RelationshipService.shared.follow(userId: targetUUID)
                    let newStatus = try await RelationshipService.shared.getRelationshipStatus(for: targetUUID)
                    await MainActor.run {
                        self.relationshipStatus = newStatus
                        FriendsViewModel.shared.removeSuggestedProfile(withId: profile.id)
                    }
                case .isSelf:
                    break
                }
            } catch {
            }
            isProcessingFollow = false
        }
    }
    
    private func loadRelationshipStatus() {
        Task {
            guard let targetUUID = UUID(uuidString: profile.id) else { return }
            do {
                relationshipStatus = try await RelationshipService.shared.getRelationshipStatus(for: targetUUID)
            } catch {
                relationshipStatus = .notFollowing
            }
        }
    }
    
    private func loadReviewCount() {
        Task {
            do {
                let reviews = try await UnifiedReviewService.shared.fetchUserReviewsExcludingDiscoveries(userId: profile.id, limit: 1000, offset: 0)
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
    
    private func loadLastListenedSong() {
        Task {
            do {
                let song = try await ListeningHistoryService.shared.fetchLastListenedSong(for: profile.id)
                await MainActor.run {
                    lastListenedSong = song
                }
            } catch {
                await MainActor.run {
                    lastListenedSong = nil
                }
            }
        }
    }
}

#Preview {
    SuggestedFriendsListView(profiles: [])
}

// MARK: - All Users List View
struct AllUsersListView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var users: [Profile] = []
    @State private var isLoading = true
    @State private var searchText = ""
    @State private var selectedProfileForNavigation: UUID? = nil

    private var filteredUsers: [Profile] {
        guard !searchText.isEmpty else { return users }
        return users.filter { profile in
            let name = profile.display_name ?? profile.username ?? ""
            let username = profile.username ?? ""
            let bio = profile.bio ?? ""
            return name.localizedCaseInsensitiveContains(searchText) ||
                   username.localizedCaseInsensitiveContains(searchText) ||
                   bio.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if filteredUsers.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "person.2")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary)
                        Text("No people to follow found")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredUsers) { profile in
                                Button(action: {
                                    selectedProfileForNavigation = UUID(uuidString: profile.id)
                                }) {
                                    SearchResultCard(profile: profile)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 16)
                    }
                }
            }
            .background(Color(.systemBackground))
            .navigationTitle("People to Follow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .searchable(text: $searchText, prompt: "Search people...")
            .task {
                do {
                    let list = try await FriendsService.shared.fetchAllUsersNotFollowing(limit: 2000)
                    await MainActor.run {
                        self.users = list
                        self.isLoading = false
                    }
                } catch {
                    await MainActor.run {
                        self.users = []
                        self.isLoading = false
                    }
                }
            }
            .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
                UserProfileView(userID: profileId, showCustomNavBar: true)
                    .environmentObject(authViewModel)
            }
            .onDisappear {
                // Reset navigation state when modal is dismissed
                selectedProfileForNavigation = nil
            }
        }
    }
}
