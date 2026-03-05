import SwiftUI

struct FollowListView: View {
    let profiles: [Profile]
    let listType: ListType
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var relationshipStatuses: [String: RelationshipStatus] = [:]
    @State private var selectedProfileForNavigation: UUID? = nil
    @Environment(\.dismiss) private var dismiss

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
        NavigationStack {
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
                                Button(action: {
                                    selectedProfileForNavigation = UUID(uuidString: profile.id) ?? UUID()
                                }) {
                                    ModernUserRowView(user: profile,
                                                      initialRelationshipStatus: relationshipStatuses[profile.id.lowercased()] ?? .notFollowing)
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
                ToolbarItem(placement: .navigationBarLeading) {
                    FrostedIconButton(systemName: "chevron.left", action: { dismiss() })
                }
                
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
        .onAppear {
            // FollowListView: View appeared
            Task {
                await fetchAndCacheAllRelationshipStatuses()
            }
        }
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
        }
    }

    private func fetchAndCacheAllRelationshipStatuses() async {
        let profileIDs = profiles.compactMap { UUID(uuidString: $0.id) }
        // FollowListView: Starting to fetch relationship statuses
        
        guard !profileIDs.isEmpty else { 
            // FollowListView: No valid profile IDs found, returning early
            return 
        }
        
        // Fetch the actual relationship status for all provided profiles
        // FollowListView: Fetching relationship statuses from server
        
        do {
            let statuses = try await RelationshipService.shared.getRelationshipStatuses(for: profileIDs)
            // FollowListView: Successfully fetched relationship statuses from server
            
            var statusDict: [String: RelationshipStatus] = [:]
            for (uuid, status) in statuses {
                // Use lowercase for consistent key matching
                let lowercaseUUID = uuid.uuidString.lowercased()
                statusDict[lowercaseUUID] = status
                // Find the profile name for better logging
                let profileName = profiles.first(where: { $0.id.lowercased() == lowercaseUUID })?.display_name ?? 
                                profiles.first(where: { $0.id.lowercased() == lowercaseUUID })?.username ?? "Unknown"
                // FollowListView: Status cached
            }
            self.relationshipStatuses = statusDict
            // FollowListView: Processing complete
            
            // Log any profiles that didn't get a status
            let missingProfiles = profiles.filter { profile in
                !statusDict.keys.contains(profile.id.lowercased())
            }
            if !missingProfiles.isEmpty {
                // FollowListView: Missing statuses for some profiles
                for profile in missingProfiles {
                                          // Missing status for profile
                }
            }
        } catch {
            // If the fetch fails, we'll gracefully leave the buttons in their default state.
            // FollowListView: Error fetching relationship statuses
        }
    }
}

struct ModernUserRowView: View {
    let user: Profile
    let initialRelationshipStatus: RelationshipStatus
    @State private var relationshipStatus: RelationshipStatus
    @State private var isLoadingRelationship = false
    
    init(user: Profile, initialRelationshipStatus: RelationshipStatus) {
        self.user = user
        self.initialRelationshipStatus = initialRelationshipStatus
        self._relationshipStatus = State(initialValue: initialRelationshipStatus)
        
        let userName = user.display_name ?? user.username ?? "Unknown"
        // ModernUserRowView: Initializing view
    }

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
        .onChange(of: initialRelationshipStatus) { newStatus in
            // This ensures the row updates if the parent view's data changes
            // after the row has already been initialized.
            let userName = user.display_name ?? user.username ?? "Unknown"
            // ModernUserRowView: Status changed
            relationshipStatus = newStatus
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
            // ModernUserRowView: Follow failed - invalid user ID
            return 
        }
        
        let userName = user.display_name ?? user.username ?? "Unknown"
        // ModernUserRowView: Starting follow action
        
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.follow(userId: userId)
            // ModernUserRowView: Successfully called follow
            
            if let newStatus = try? await RelationshipService.shared.getRelationshipStatus(for: userId) {
                // ModernUserRowView: Fetched new status
                self.relationshipStatus = newStatus
            } else {
                // ModernUserRowView: Could not fetch new status, keeping current status
            }
            self.isLoadingRelationship = false
        } catch {
            // ModernUserRowView: Follow failed
            self.isLoadingRelationship = false
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: user.id) else { 
            // ModernUserRowView: Unfollow failed - invalid user ID
            return 
        }
        
        let userName = user.display_name ?? user.username ?? "Unknown"
        // ModernUserRowView: Starting unfollow action
        
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            // ModernUserRowView: Successfully called unfollow
            self.relationshipStatus = .notFollowing
            // ModernUserRowView: Set relationship status to .notFollowing
            self.isLoadingRelationship = false
        } catch {
            // ModernUserRowView: Unfollow failed
            self.isLoadingRelationship = false
        }
    }
}
