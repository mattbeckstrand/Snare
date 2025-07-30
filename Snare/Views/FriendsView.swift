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
                    
                    // Popular Users Section (Carousel)
                    if !viewModel.popularTastemakers.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionHeaderView(title: "Our recommendations")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 16) {
                                    ForEach(viewModel.popularTastemakers.prefix(10)) { tastemaker in
                                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: tastemaker.profile.id) ?? UUID())) {
                                            TastemakerCardView(tastemaker: tastemaker)
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        }
                        .padding(.vertical, 8)
                    }

                    // Contacts Section
                    if !viewModel.contactProfiles.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionHeaderView(title: "Your Contacts on Snare")
                            
                            VStack(spacing: 0) {
                                ForEach(viewModel.contactProfiles) { profile in
                                    NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
                                        UserRowView(user: profile)
                                            .padding(.horizontal, 20)
                                            .padding(.vertical, 12)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                        }
                        .padding(.vertical, 8)
                    }

                    // Suggested Section - Modern Card Design
                    if !viewModel.suggestedProfiles.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionHeaderView(title: "Suggested For You")
                            
                            VStack(spacing: 12) {
                                ForEach(viewModel.suggestedProfiles.prefix(4)) { profile in
                                    CompactSuggestedFriendCard(profile: profile)
                                }
                                
                                if viewModel.suggestedProfiles.count > 4 {
                                    Button(action: { showAllSuggested = true }) {
                                        HStack {
                                            Spacer()
                                            Text("See More")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundColor(.blue)
                                            Spacer()
                                        }
                                        .padding(.vertical, 12)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12)
                                                .fill(Color(.systemGray6))
                                        )
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            .padding(.horizontal, 20)
                        }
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
                SuggestedFriendsListView(profiles: viewModel.suggestedProfiles)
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
                
            case .isSelf:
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
        // Preload profile images for popular tastemakers
        let tastemakerUrls = viewModel.popularTastemakers.compactMap { $0.profile.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in tastemakerUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        // Preload profile images for contact profiles
        let contactUrls = viewModel.contactProfiles.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in contactUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        // Preload profile images for suggested profiles
        let suggestedUrls = viewModel.suggestedProfiles.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in suggestedUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        print("👥 [FriendsView] Preloaded \(tastemakerUrls.count + contactUrls.count + suggestedUrls.count) profile images")
    }
}

#Preview {
    FriendsView()
        .environmentObject(AuthViewModel())
} 