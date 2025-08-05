import SwiftUI

struct FriendsView: View {
    @ObservedObject private var viewModel = FriendsViewModel.shared
    @State private var showAllSuggested = false
    @State private var searchText = ""
    @State private var searchResults: [Profile] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var searchTask: Task<Void, Never>?
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Header Section
                    headerSection
                    
                    // Content based on state
                    if viewModel.isLoading && searchText.isEmpty {
                        loadingSection
                    } else if let error = viewModel.errorMessage, searchText.isEmpty {
                        errorSection(error)
                    } else if !searchText.isEmpty {
                        searchResultsSection
                    } else if !viewModel.recommendedPeople.isEmpty {
                        recommendationsSection
                    } else {
                        emptyStateSection
                    }
                }
            }
            .navigationTitle("Friends")
            .navigationBarTitleDisplayMode(.large)
            .refreshable {
                await viewModel.refreshAll()
            }
            .searchable(text: $searchText, prompt: "Search people...")
            .onChange(of: searchText) { newValue in
                // Cancel previous search task
                searchTask?.cancel()
                
                // Create new search task with debounce
                searchTask = Task {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 second debounce
                    if !Task.isCancelled {
                        await performSearch(query: newValue)
                    }
                }
            }
            .onAppear {
                Task {
                    await preloadFriendsProfileImages()
                    await viewModel.loadInitialData()
                }
            }
            .sheet(isPresented: $showAllSuggested) {
                PeopleToFollowListView(recommendedPeople: viewModel.recommendedPeople)
            }
        }
    }
    
    // MARK: - Header Section
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("People to Follow")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.primary)
                .padding(.horizontal, 20)
                .padding(.top, 8)
            
            Text("Discover new music tastemakers and connect with friends")
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(.secondary)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
    }
    
    // MARK: - Loading Section
    private var loadingSection: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
                .padding(.top, 40)
            
            Text("Finding people for you...")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }
    
    // MARK: - Error Section
    private func errorSection(_ error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.orange)
                .padding(.top, 40)
            
            Text("Something went wrong")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            Text(error)
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Button("Try Again") {
                Task {
                    await viewModel.refreshAll()
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.blue)
            .cornerRadius(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }
    
    // MARK: - Search Results Section
    private var searchResultsSection: some View {
        VStack(spacing: 0) {
            if isSearching {
                searchLoadingSection
            } else if let error = searchError {
                searchErrorSection(error)
            } else if searchResults.isEmpty {
                noSearchResultsSection
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(searchResults) { profile in
                        if let userID = UUID(uuidString: profile.id) {
                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                                SearchResultCard(profile: profile)
                            }
                            .buttonStyle(PlainButtonStyle())
                        } else {
                            SearchResultCard(profile: profile)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }
    
    // MARK: - Search Loading Section
    private var searchLoadingSection: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
                .padding(.top, 40)
            
            Text("Searching...")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }
    
    // MARK: - Search Error Section
    private func searchErrorSection(_ error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.orange)
                .padding(.top, 40)
            
            Text("Search failed")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            Text(error)
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Button("Try Again") {
                Task {
                    await performSearch(query: searchText)
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.blue)
            .cornerRadius(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }
    
    // MARK: - Recommendations Section
    private var recommendationsSection: some View {
        VStack(spacing: 0) {
            LazyVStack(spacing: 12) {
                ForEach(viewModel.recommendedPeople.prefix(10)) { recommendedPerson in
                    if let userID = UUID(uuidString: recommendedPerson.profile.id) {
                        NavigationLink(destination: ProfileNavigationHelper.profileView(for: userID)) {
                            EnhancedPersonCard(recommendedPerson: recommendedPerson)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        EnhancedPersonCard(recommendedPerson: recommendedPerson)
                    }
                }
                
                // Show "See More" if there are more recommendations
                if viewModel.recommendedPeople.count > 10 {
                    seeMoreButton
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(Color(.systemBackground))
                        .cornerRadius(16)
                        .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }
    
    // MARK: - See More Button
    private var seeMoreButton: some View {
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
    
    // MARK: - No Search Results Section
    private var noSearchResultsSection: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
                .padding(.top, 40)
            
            Text("No results found")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            Text("Try searching with a different name or username")
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }
    
    // MARK: - Empty State Section
    private var emptyStateSection: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.2.circle")
                .font(.system(size: 60))
                .foregroundColor(.secondary)
                .padding(.top, 60)
            
            Text("No recommendations yet")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.primary)
            
            Text("We're working on finding great people for you to follow. Check back soon!")
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Button("Refresh") {
                Task {
                    await viewModel.refreshAll()
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.blue)
            .cornerRadius(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Search Functionality
    private func performSearch(query: String) async {
        // Clear previous results
        await MainActor.run {
            searchResults.removeAll()
            searchError = nil
        }
        
        // Don't search if query is too short
        guard query.count >= 2 else {
            await MainActor.run {
                isSearching = false
            }
            return
        }
        
        await MainActor.run {
            isSearching = true
        }
        
        do {
            // Search all users in the database using RelationshipService which returns Profile objects
            let currentUserId = AuthService.shared.session?.user.id
            let profiles = try await RelationshipService.shared.searchUsers(query: query, currentUserId: currentUserId)
            
            await MainActor.run {
                self.searchResults = profiles
                self.isSearching = false
            }
        } catch {
            await MainActor.run {
                self.searchError = "Search failed: \(error.localizedDescription)"
                self.isSearching = false
            }
        }
    }
}

// MARK: - Search Result Card
struct SearchResultCard: View {
    let profile: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var isLoadingRelationship = false
    @State private var buttonScale: CGFloat = 1.0
    
    var body: some View {
        HStack(spacing: 16) {
            // Profile Avatar
            ProfileAvatar(avatarUrl: profile.avatar_url, size: 60)
                .overlay(
                    RoundedRectangle(cornerRadius: 30)
                        .stroke(Color(.systemGray5), lineWidth: 1)
                )
            
            // User Info
            VStack(alignment: .leading, spacing: 6) {
                // Name and username
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.displayName ?? profile.username ?? "Unknown")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if let username = profile.username {
                        Text("@\(username)")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        }
                }
                
                // Bio if available
                if let bio = profile.bio, !bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(bio)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }
            
            Spacer(minLength: 8)
            
            // Follow Button
            followButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        .onAppear {
            Task {
                await loadRelationshipStatus()
            }
        }
    }
    
    @ViewBuilder
    private var followButton: some View {
        if isLoadingRelationship {
            ProgressView()
                .scaleEffect(0.8)
                .frame(width: 84, height: 36)
        } else {
            switch relationshipStatus {
            case .following:
                Button(action: { 
                    Task { await unfollowUser() }
                }) {
                    Text("Following")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 84, height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(18)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: buttonScale)
                
            case .notFollowing:
                Button(action: { 
                    Task { await followUser() }
                }) {
                    Text("Follow")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 84, height: 36)
                        .background(Color.blue)
                        .cornerRadius(18)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: buttonScale)
                
            case .pending:
                Button(action: {}) {
                    Text("Requested")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 84, height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(18)
                }
                .disabled(true)
                
            case .isSelf:
                EmptyView()
                
            case .hasPendingRequest:
                Button(action: {}) {
                    Text("Requested")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 84, height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(18)
                }
                .disabled(true)
            }
        }
    }
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        await MainActor.run {
            isLoadingRelationship = true
        }
        
        do {
            let status = try await RelationshipService.shared.getRelationshipStatus(for: userId)
            await MainActor.run {
                self.relationshipStatus = status
                self.isLoadingRelationship = false
            }
        } catch {
            await MainActor.run {
                self.relationshipStatus = .notFollowing
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // Immediately update UI for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            self.relationshipStatus = isPrivate ? .pending : .following
        }
        
        // Animate button press
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            buttonScale = 0.95
        }
        
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        do {
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            try await RelationshipService.shared.follow(userId: userId, isPrivate: isPrivate)
            
            await MainActor.run {
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Success haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.success)
            }
        } catch {
            await MainActor.run {
                // Revert the UI change if the API call failed
                self.relationshipStatus = .notFollowing
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Error haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.error)
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // Immediately update UI for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            self.relationshipStatus = .notFollowing
        }
        
        // Animate button press
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            buttonScale = 0.95
        }
        
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            await MainActor.run {
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Success haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.success)
            }
        } catch {
            await MainActor.run {
                // Revert the UI change if the API call failed
                self.relationshipStatus = .following
                self.isProcessingFollow = false
                
                // Animate button back to normal size
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    buttonScale = 1.0
                }
                
                // Error haptic feedback
                let notificationFeedback = UINotificationFeedbackGenerator()
                notificationFeedback.notificationOccurred(.error)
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
    }
}

#Preview {
    FriendsView()
        .environmentObject(AuthViewModel())
} 