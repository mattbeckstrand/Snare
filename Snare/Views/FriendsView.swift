import SwiftUI

struct FriendsView: View {
    @ObservedObject private var viewModel = FriendsViewModel.shared
    @State private var showAllSuggested = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if viewModel.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 20)
                    } else if let error = viewModel.errorMessage {
                        Text(error)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 20)
                    }
                    
                    // Unified People to Follow Section
                    if !viewModel.recommendedPeople.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionHeaderView(title: "People to Follow")
                            
                            LazyVStack(spacing: 0) {
                                ForEach(viewModel.recommendedPeople.prefix(10)) { recommendedPerson in
                                    EnhancedPersonCard(recommendedPerson: recommendedPerson)
                                    
                                    // Add divider between cards (except for last one)
                                    if recommendedPerson.id != viewModel.recommendedPeople.prefix(10).last?.id {
                                        Divider()
                                            .padding(.leading, 84) // Align with text content
                                    }
                                }
                                
                                // Show "See More" if there are more recommendations
                                if viewModel.recommendedPeople.count > 10 {
                                    Button(action: { showAllSuggested = true }) {
                                        HStack {
                                            Spacer()
                                            Text("See More")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundColor(.blue)
                                            Spacer()
                                        }
                                        .padding(.vertical, 16)
                                        .background(Color(.systemBackground))
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            .background(Color(.systemBackground))
                            .cornerRadius(12)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                }
            }
            .navigationTitle("Friends")
            .refreshable {
                await viewModel.refreshAll()
            }
            .onAppear {
                // SEAMLESS PROFILE LOADING: Preload profile images for friends page
                Task {
                    await preloadFriendsProfileImages()
                }
            }
            .sheet(isPresented: $showAllSuggested) {
                PeopleToFollowListView(recommendedPeople: viewModel.recommendedPeople)
            }
            .onAppear {
                Task {
                    await viewModel.loadInitialData()
                }
            }
        }
    }
}

// Compact version of the suggested friend card for the main friends view
struct CompactSuggestedFriendCard: View {
    let profile: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var isLoadingRelationship = false
    
    var body: some View {
        if let userID = UUID(uuidString: profile.id) {
            NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                rowContent
            }
            .buttonStyle(PlainButtonStyle())
        } else {
            rowContent
        }
    }
    
    private var rowContent: some View {
        HStack(spacing: 12) {
            // Profile image
            ProfileAvatar(avatarUrl: profile.avatar_url, size: 54)
            
            // User info
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName ?? profile.username ?? "Unknown")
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
                        .background(Color(.systemGray6))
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
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                .disabled(true)
                
            case .isSelf, .hasPendingRequest:
                EmptyView()
            }
        }
    }
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        do {
            let status = try await RelationshipService.shared.getRelationshipStatus(for: userId)
            await MainActor.run {
                self.relationshipStatus = status
            }
        } catch {
        }
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        isLoadingRelationship = true
        
        do {
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            try await RelationshipService.shared.follow(userId: userId, isPrivate: isPrivate)
            await MainActor.run {
                self.relationshipStatus = isPrivate ? .pending : .following
                self.isLoadingRelationship = false
                FriendsViewModel.shared.removeSuggestedProfile(withId: profile.id)
            }
        } catch {
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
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

// MARK: - Profile Image Preloading

extension FriendsView {
    private func preloadFriendsProfileImages() async {
        // Preload profile images for recommended people
        let recommendedUrls = viewModel.recommendedPeople.compactMap { $0.profile.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in recommendedUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        // Legacy: Preload profile images for popular tastemakers (if still being used)
        let tastemakerUrls = viewModel.popularTastemakers.compactMap { $0.profile.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in tastemakerUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        // Legacy: Preload profile images for suggested profiles (if still being used)
        let suggestedUrls = viewModel.suggestedProfiles.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in suggestedUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        let totalPreloaded = recommendedUrls.count + tastemakerUrls.count + suggestedUrls.count
        print("👥 [FriendsView] Preloaded \(totalPreloaded) profile images (\(recommendedUrls.count) from unified recommendations)")
    }
}

#Preview {
    FriendsView()
        .environmentObject(AuthViewModel())
} 