import SwiftUI

struct FollowListView: View {
    let profiles: [Profile]
    let listType: ListType
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var relationshipStatuses: [String: RelationshipStatus] = [:]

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
            print("📋 FollowListView: View appeared for \(listType == .followers ? "FOLLOWERS" : "FOLLOWING") list with \(profiles.count) profiles")
            Task {
                await fetchAndCacheAllRelationshipStatuses()
            }
        }
    }

    private func fetchAndCacheAllRelationshipStatuses() async {
        let profileIDs = profiles.compactMap { UUID(uuidString: $0.id) }
        print("📋 FollowListView: Starting to fetch relationship statuses for \(listType == .followers ? "FOLLOWERS" : "FOLLOWING") list")
        print("📋 FollowListView: Total profiles: \(profiles.count), Valid UUIDs: \(profileIDs.count)")
        
        guard !profileIDs.isEmpty else { 
            print("📋 FollowListView: No valid profile IDs found, returning early")
            return 
        }
        
        // For the "following" list, we know the status is always "following".
        // This is a client-side assumption that simplifies the logic.
        if listType == .following {
            print("📋 FollowListView: Processing FOLLOWING list - setting all statuses to .following")
            var statuses: [String: RelationshipStatus] = [:]
            for profile in profiles {
                statuses[profile.id.lowercased()] = .following
                print("📋 FollowListView: Set status for \(profile.display_name ?? profile.username ?? "Unknown") (\(profile.id.lowercased())) = .following")
            }
            self.relationshipStatuses = statuses
            print("📋 FollowListView: FOLLOWING list processing complete. Total statuses cached: \(statuses.count)")
            return
        }

        // For the "followers" list, we need to fetch the actual relationship status.
        print("📋 FollowListView: Processing FOLLOWERS list - fetching actual relationship statuses from server")
        print("📋 FollowListView: Profile IDs to fetch: \(profileIDs.map { $0.uuidString })")
        
        do {
            let statuses = try await RelationshipService.shared.getRelationshipStatuses(for: profileIDs)
            print("📋 FollowListView: Successfully fetched \(statuses.count) relationship statuses from server")
            
            var statusDict: [String: RelationshipStatus] = [:]
            for (uuid, status) in statuses {
                // Use lowercase for consistent key matching
                let lowercaseUUID = uuid.uuidString.lowercased()
                statusDict[lowercaseUUID] = status
                // Find the profile name for better logging
                let profileName = profiles.first(where: { $0.id.lowercased() == lowercaseUUID })?.display_name ?? 
                                profiles.first(where: { $0.id.lowercased() == lowercaseUUID })?.username ?? "Unknown"
                print("📋 FollowListView: Status for \(profileName) (\(lowercaseUUID)) = \(status)")
            }
            self.relationshipStatuses = statusDict
            print("📋 FollowListView: FOLLOWERS list processing complete. Total statuses cached: \(statusDict.count)")
            
            // Log any profiles that didn't get a status
            let missingProfiles = profiles.filter { profile in
                !statusDict.keys.contains(profile.id.lowercased())
            }
            if !missingProfiles.isEmpty {
                print("📋 FollowListView: ⚠️ Missing statuses for \(missingProfiles.count) profiles:")
                for profile in missingProfiles {
                    print("📋 FollowListView: ⚠️ Missing: \(profile.display_name ?? profile.username ?? "Unknown") (\(profile.id))")
                }
            }
        } catch {
            // If the fetch fails, we'll gracefully leave the buttons in their default state.
            print("📋 FollowListView: ❌ Error fetching relationship statuses: \(error)")
            print("📋 FollowListView: ❌ Will use default .notFollowing status for all profiles")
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
        print("👤 ModernUserRowView: Initializing view for \(userName) (\(user.id)) with status: \(initialRelationshipStatus)")
    }

    var body: some View {
        HStack(spacing: 12) {
            // Profile image
            if let userID = UUID(uuidString: user.id) {
                NavigationLink(destination: UserProfileView(userID: userID)) {
                    ProfileAvatar(avatarUrl: user.avatar_url, size: 54)
                }
                .buttonStyle(PlainButtonStyle())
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
        .onChange(of: initialRelationshipStatus) { newStatus in
            // This ensures the row updates if the parent view's data changes
            // after the row has already been initialized.
            let userName = user.display_name ?? user.username ?? "Unknown"
            print("👤 ModernUserRowView: Status changed for \(userName) from \(relationshipStatus) to \(newStatus)")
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
            print("👤 ModernUserRowView: ❌ Follow failed - invalid user ID for \(user.display_name ?? user.username ?? "Unknown")")
            return 
        }
        
        let userName = user.display_name ?? user.username ?? "Unknown"
        print("👤 ModernUserRowView: Starting follow action for \(userName) (\(userId.uuidString))")
        print("👤 ModernUserRowView: Current relationship status: \(relationshipStatus)")
        
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.follow(userId: userId)
            print("👤 ModernUserRowView: ✅ Successfully called follow for \(userName)")
            
            if let newStatus = try? await RelationshipService.shared.getRelationshipStatus(for: userId) {
                print("👤 ModernUserRowView: ✅ Fetched new status for \(userName): \(newStatus)")
                self.relationshipStatus = newStatus
            } else {
                print("👤 ModernUserRowView: ⚠️ Could not fetch new status for \(userName), keeping current status")
            }
            self.isLoadingRelationship = false
        } catch {
            print("👤 ModernUserRowView: ❌ Follow failed for \(userName): \(error)")
            self.isLoadingRelationship = false
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: user.id) else { 
            print("👤 ModernUserRowView: ❌ Unfollow failed - invalid user ID for \(user.display_name ?? user.username ?? "Unknown")")
            return 
        }
        
        let userName = user.display_name ?? user.username ?? "Unknown"
        print("👤 ModernUserRowView: Starting unfollow action for \(userName) (\(userId.uuidString))")
        print("👤 ModernUserRowView: Current relationship status: \(relationshipStatus)")
        
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            print("👤 ModernUserRowView: ✅ Successfully called unfollow for \(userName)")
            self.relationshipStatus = .notFollowing
            print("👤 ModernUserRowView: ✅ Set relationship status to .notFollowing for \(userName)")
            self.isLoadingRelationship = false
        } catch {
            print("👤 ModernUserRowView: ❌ Unfollow failed for \(userName): \(error)")
            self.isLoadingRelationship = false
        }
    }
}
