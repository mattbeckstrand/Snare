import SwiftUI

struct FollowListView: View {
    let profiles: [Profile]
    let listType: ListType
    @State private var searchText = ""
    @State private var showSearch = false
    
    enum ListType {
        case followers
        case following
    }
    
    private var filteredProfiles: [Profile] {
        if searchText.isEmpty {
            return profiles
        } else {
            return profiles.filter { profile in
                let displayName = profile.display_name ?? ""
                let username = profile.username ?? ""
                let bio = profile.bio ?? ""
                
                return displayName.localizedCaseInsensitiveContains(searchText) ||
                       username.localizedCaseInsensitiveContains(searchText) ||
                       bio.localizedCaseInsensitiveContains(searchText)
            }
        }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search bar (shown when search is active)
                if showSearch {
                    HStack {
                        HStack(spacing: 12) {
                            Image(systemName: "magnifyingglass")
                                .appTextStyle(.body)
                                .foregroundColor(.secondary)
                            
                            TextField("Search \(listType == .followers ? "followers" : "following")...", text: $searchText)
                                .appTextStyle(.body)
                                .textFieldStyle(PlainTextFieldStyle())
                            
                            if !searchText.isEmpty {
                                Button(action: { searchText = "" }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .appTextStyle(.body)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.systemGray6))
                        )
                        
                        Button(action: {
                            showSearch = false
                            searchText = ""
                        }) {
                            Text("Cancel")
                                .appTextStyle(.body)
                                .foregroundColor(.blue)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                
                // Profiles list
                if filteredProfiles.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: showSearch ? "magnifyingglass" : (listType == .followers ? "person.2" : "person.2.fill"))
                            .font(.system(size: 24, weight: .light))
                            .foregroundColor(.secondary)
                        
                        Text(showSearch ? "No results found" : "No \(listType == .followers ? "followers" : "following") yet")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemBackground))
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                                                    ForEach(filteredProfiles) { profile in
                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
                                ModernUserRowView(user: profile)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .navigationTitle(listType == .followers ? "Followers" : "Following")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        showSearch.toggle()
                        if !showSearch {
                            searchText = ""
                        }
                    }) {
                        Image(systemName: showSearch ? "xmark" : "magnifyingglass")
                            .appTextStyle(.body)
                            .foregroundColor(.blue)
                    }
                }
            }
        }
    }
}

struct ModernUserRowView: View {
    let user: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isLoadingRelationship = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Profile image
            if let userID = UUID(uuidString: user.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar(avatarUrl: user.avatar_url, size: 54)
                }
                .buttonStyle(PlainButtonStyle())
                .onAppear {
                    // Check if current user is blocked by this user
                    Task {
                        if let currentUserId = try? await ProfileService.shared.getCurrentUserId() {
                            let isBlocked = (try? await BlockService.shared.isUserBlocked(by: userID, blockedId: currentUserId)) ?? false
                            if isBlocked {
                                // Dismiss the navigation if blocked
                                DispatchQueue.main.async {
                                    // This will be handled by the UserProfileView dismissal
                                }
                            }
                        }
                    }
                }
            } else {
                ProfileAvatar(avatarUrl: user.avatar_url, size: 54)
            }
            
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
        .onAppear {
            Task {
                await loadRelationshipStatus()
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
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: user.id) else { return }
        
        do {
            let status = try await RelationshipService.shared.getRelationshipStatus(for: userId)
            await MainActor.run {
                self.relationshipStatus = status
            }
        } catch {
        }
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: user.id) else { return }
        
        isLoadingRelationship = true
        
        do {
            let isPrivate = user.privacy_settings?.is_private_account ?? false
            try await RelationshipService.shared.follow(userId: userId, isPrivate: isPrivate)
            await MainActor.run {
                self.relationshipStatus = isPrivate ? .pending : .following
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
