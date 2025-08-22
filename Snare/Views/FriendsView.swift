import SwiftUI

struct FriendsView: View {
    @ObservedObject private var viewModel = FriendsViewModel.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showAllSuggested = false
    @State private var showAllUsers = false
    @State private var searchText = ""
    @State private var searchResults: [Profile] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var selectedTab: FriendsTab = .peopleToFollow
    @State private var selectedProfileForNavigation: UUID? = nil
    
    enum FriendsTab: String, CaseIterable {
        case peopleToFollow = "Suggested Followers"
        case following = "Following"
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Tab Selector
                tabSelector
                
                // Tab Content with Swipe Navigation
                TabView(selection: $selectedTab) {
                    // Suggested Followers Tab
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            peopleToFollowContent
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                    .tag(FriendsTab.peopleToFollow)
                    
                    // Following Tab
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            followingContent
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                    .tag(FriendsTab.following)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                .animation(.easeInOut(duration: 0.3), value: selectedTab)
                .onChange(of: selectedTab) { newTab in
                    // This ensures the tab selector stays in sync with swipe navigation
                }
            }
            .navigationTitle("Friends")
            .navigationBarTitleDisplayMode(.large)
            .refreshable {
                // PERF OPTIMIZATION: Use force refresh for pull-to-refresh
                await viewModel.refreshAll(forceRefresh: true)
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
                    // PERF OPTIMIZATION: Load data using the new caching strategy
                    await viewModel.loadInitialData()
                    
                    // Refresh recommendations to ensure followed users are removed
                    // This ensures that when returning to the page, recommendations exclude already followed users
                    await viewModel.refreshAll(forceRefresh: true)
                    
                    // PERF OPTIMIZATION: Preload images asynchronously without blocking UI
                    Task.detached(priority: .utility) {
                        await self.preloadFriendsProfileImages()
                    }
                }
            }
            .sheet(isPresented: $showAllSuggested) {
                PeopleToFollowListView(recommendedPeople: viewModel.recommendedPeople)
                    .environmentObject(authViewModel)
            }
            .sheet(isPresented: $showAllUsers) {
                AllUsersListView()
                    .environmentObject(authViewModel)
            }
            .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
                UserProfileView(userID: profileId, showCustomNavBar: true)
                    .environmentObject(authViewModel)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateToProfile"))) { notification in
                // Only handle navigation if no modals are currently active
                if !showAllSuggested && !showAllUsers {
                    if let userId = notification.userInfo?["userId"] as? UUID {
                        selectedProfileForNavigation = userId
                    }
                }
            }
            .onChange(of: showAllSuggested) { isShowing in
                if !isShowing {
                    // Clear navigation state when modal is dismissed
                    selectedProfileForNavigation = nil
                }
            }
            .onChange(of: showAllUsers) { isShowing in
                if !isShowing {
                    // Clear navigation state when modal is dismissed
                    selectedProfileForNavigation = nil
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ReturnFromProfile"))) { _ in
                // Refresh recommendations when returning from profile to ensure followed users are removed
                Task {
                    await viewModel.refreshAll(forceRefresh: true)
                }
            }
        }
    }
    
    // MARK: - Tab Selector
    private var tabSelector: some View {
        HStack(spacing: 0) {
            ForEach(FriendsTab.allCases, id: \.self) { tab in
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        selectedTab = tab
                    }
                }) {
                    VStack(spacing: 4) {
                        Text(tab.rawValue)
                            .font(.system(size: 15, weight: selectedTab == tab ? .semibold : .medium))
                            .foregroundColor(selectedTab == tab ? .primary : .secondary)
                        
                        // Underline indicator
                        Rectangle()
                            .fill(selectedTab == tab ? Color.blue : Color.clear)
                            .frame(height: 2)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }
    
    // MARK: - People to Follow Content
    private var peopleToFollowContent: some View {
        VStack(spacing: 16) {
            // Content based on state
            if viewModel.isLoading && viewModel.recommendedPeople.isEmpty && searchText.isEmpty {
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
    
    // MARK: - Following Content
    private var followingContent: some View {
        VStack(spacing: 16) {
            // Content based on state
            if viewModel.isLoadingFollowing && viewModel.followingPeople.isEmpty && searchText.isEmpty {
                followingLoadingSection
            } else if !searchText.isEmpty {
                searchResultsSection
            } else if !viewModel.followingPeople.isEmpty {
                followingSection
            } else {
                followingEmptyStateSection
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
    
    // MARK: - Following Header Section
    private var followingHeaderSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("People You Follow")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.primary)
                .padding(.horizontal, 20)
                .padding(.top, 8)
            
            Text("\(viewModel.followingPeople.count) people you're following")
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
    
    // MARK: - Following Loading Section
    private var followingLoadingSection: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
                .padding(.top, 40)
            
            Text("Loading your following...")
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
                    let sorted = searchResults.sorted { lhs, rhs in
                        let lhsHasAvatar = !(lhs.avatar_url ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        let rhsHasAvatar = !(rhs.avatar_url ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        if lhsHasAvatar != rhsHasAvatar { return lhsHasAvatar && !rhsHasAvatar }
                        let lName = lhs.display_name ?? lhs.username ?? ""
                        let rName = rhs.display_name ?? rhs.username ?? ""
                        return lName.localizedCaseInsensitiveCompare(rName) == .orderedAscending
                    }
                    ForEach(sorted) { profile in
                        if let userID = UUID(uuidString: profile.id) {
                            Button(action: {
                                selectedProfileForNavigation = userID
                            }) {
                                SearchResultCard(profile: profile)
                            }
                            .buttonStyle(PlainButtonStyle())
                        } else {
                            SearchResultCard(profile: profile)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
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
        VStack(spacing: 12) {
            // Header with count
            HStack {
                Text("People to follow")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Button("See All") {
                    showAllSuggested = true
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
            .padding(.bottom, 4)

            LazyVStack(spacing: 12) {
                // Show only first 10 profiles initially
                let sorted = viewModel.recommendedPeople.sorted { lhs, rhs in
                    let lhsHasAvatar = !(lhs.profile.avatar_url ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    let rhsHasAvatar = !(rhs.profile.avatar_url ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if lhsHasAvatar != rhsHasAvatar { return lhsHasAvatar && !rhsHasAvatar }
                    let lName = lhs.profile.displayName ?? lhs.profile.username ?? ""
                    let rName = rhs.profile.displayName ?? rhs.profile.username ?? ""
                    return lName.localizedCaseInsensitiveCompare(rName) == .orderedAscending
                }
                
                // Only show first 10 profiles
                ForEach(Array(sorted.prefix(10))) { recommendedPerson in
                    EnhancedPersonCardWithNavigation(recommendedPerson: recommendedPerson)
                }
            }
            .padding(.horizontal, 0)
            .padding(.bottom, 8)
        }
    }
    
    // MARK: - Following Section
    private var followingSection: some View {
        VStack(spacing: 12) {
            // Header with count
            HStack {
                Text("You follow \(viewModel.followingPeople.count) people")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                
                Spacer()
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
            .padding(.bottom, 4)
            
            // Following people list
            LazyVStack(spacing: 12) {
                ForEach(viewModel.followingPeople) { profile in
                    if let userID = UUID(uuidString: profile.id) {
                        FollowingUserCard(profile: profile, onTap: {
                            selectedProfileForNavigation = userID
                        })
                    } else {
                        FollowingUserCard(profile: profile, onTap: {})
                    }
                }
            }
            .padding(.horizontal, 0)
            .padding(.bottom, 8)
        }
    }
    
    // MARK: - Following Empty State Section
    private var followingEmptyStateSection: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.2.circle")
                .font(.system(size: 60))
                .foregroundColor(.secondary)
                .padding(.top, 40)
            
            Text("Not following anyone yet")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.primary)
            
            Text("Start following people to see their activity and discover new music together")
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            
            Button("Find People to Follow") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedTab = .peopleToFollow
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

    // MARK: - See All Users Button
    private var seeAllUsersButton: some View {
        Button(action: { showAllUsers = true }) {
            HStack {
                Spacer()
                Text("See All")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.blue)
                Spacer()
            }
            .padding(.vertical, 12)
            .background(.ultraThinMaterial)
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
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
            if viewModel.availableUsersCount == 0 {
                // User follows everyone on the app
                Image(systemName: "person.2.circle")
                    .font(.system(size: 60))
                    .foregroundColor(.green)
                    .padding(.top, 60)
                
                Text("You're following everyone!")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("You're already following everyone we can recommend. Great job building your network!")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            } else {
                // There are users available but recommendations failed to load
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 60))
                    .foregroundColor(.orange)
                    .padding(.top, 60)
                
                Text("Unable to load recommendations")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("There are \(viewModel.availableUsersCount) people you could follow, but we're having trouble loading them right now.")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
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
    @State private var currentFollowTask: Task<Void, Never>?
    
    var body: some View {
        HStack(spacing: 12) {
            // Profile Avatar
            ProfileAvatar(avatarUrl: profile.avatar_url, size: 52)
                .overlay(
                    RoundedRectangle(cornerRadius: 26)
                        .stroke(Color(.systemGray5), lineWidth: 1)
                )
            
            // User Info
            VStack(alignment: .leading, spacing: 4) {
                // Name and username
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.display_name ?? profile.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if let username = profile.username {
                        Text("@\(username)")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        }
                }
            }
            
            Spacer(minLength: 6)
            
            // Follow Button
            followButton
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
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
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.easeInOut(duration: 0.15), value: buttonScale)
                
            case .notFollowing:
                Button(action: { 
                    Task { await handleFollowAction() }
                }) {
                    Text("Follow")
                        .appTextStyle(.secondary)
                        .foregroundColor(.white)
                        .frame(width: 88, height: 32)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.easeInOut(duration: 0.15), value: buttonScale)
                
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
    
    private func handleFollowAction() async {
        // If already processing, cancel the current request
        if isProcessingFollow {
            await cancelFollowRequest()
            return
        }
        
        // Otherwise, start a new follow request
        await followUser()
    }
    
    private func cancelFollowRequest() async {
        // Cancel the current task
        currentFollowTask?.cancel()
        
        // Reset UI state
        await MainActor.run {
            isProcessingFollow = false
            relationshipStatus = .notFollowing
            
            withAnimation(.easeInOut(duration: 0.15)) {
                buttonScale = 1.0
            }
        }
        
        // Light haptic feedback for cancellation
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // PERF OPTIMIZATION: Immediate UI update for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            self.relationshipStatus = isPrivate ? .pending : .following
        }
        
        // PERF OPTIMIZATION: Faster, snappier animation
        withAnimation(.easeInOut(duration: 0.15)) {
            buttonScale = 0.95
        }
        
        // PERF OPTIMIZATION: Lighter haptic for faster feel
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        // PERF OPTIMIZATION: Run API call in background without blocking UI
        currentFollowTask = Task.detached(priority: .userInitiated) {
            do {
                let isPrivate = self.profile.privacy_settings?.is_private_account ?? false
                try await RelationshipService.shared.follow(userId: userId)
                
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                await MainActor.run {
                    self.isProcessingFollow = false
                    
                    // PERF OPTIMIZATION: Quick animation back
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Don't remove the card immediately - let it stay so user can unfollow
                    // The card will be removed when they navigate away and come back
                }
                
            } catch {
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                await MainActor.run {
                    // Revert the UI change if the API call failed
                    self.relationshipStatus = .notFollowing
                    self.isProcessingFollow = false
                    
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Error haptic feedback
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // PERF OPTIMIZATION: Immediate UI update for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            self.relationshipStatus = .notFollowing
        }
        
        // PERF OPTIMIZATION: Faster, snappier animation
        withAnimation(.easeInOut(duration: 0.15)) {
            buttonScale = 0.95
        }
        
        // PERF OPTIMIZATION: Lighter haptic for faster feel
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        // PERF OPTIMIZATION: Run API call in background without blocking UI
        Task.detached(priority: .userInitiated) {
            do {
                try await RelationshipService.shared.unfollow(userId: userId)
                
                await MainActor.run {
                    self.isProcessingFollow = false
                    
                    // PERF OPTIMIZATION: Quick animation back
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                }
                
                // Don't refresh the recommendations list - keep the card visible
                // The card will naturally disappear when the user navigates away and back
                
            } catch {
                await MainActor.run {
                    // Revert the UI change if the API call failed
                    self.relationshipStatus = .following
                    self.isProcessingFollow = false
                    
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Error haptic feedback
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }
}

// MARK: - Following User Card
struct FollowingUserCard: View {
    let profile: Profile
    let onTap: () -> Void
    
    @State private var relationshipStatus: RelationshipStatus = .following
    @State private var isProcessingUnfollow = false
    @State private var isLoadingRelationship = false
    @State private var buttonScale: CGFloat = 1.0
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Profile Avatar
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 52)
                    .overlay(
                        RoundedRectangle(cornerRadius: 26)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                
                // User Info
                VStack(alignment: .leading, spacing: 4) {
                    // Name and username
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.display_name ?? profile.username ?? "Unknown")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        
                        if let username = profile.username {
                            Text("@\(username)")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    
                    // Show if user is a tastemaker
                    if profile.tastemaker == true {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundColor(.orange)
                            
                            Text("Tastemaker")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.orange)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.1))
                        .cornerRadius(6)
                    }
                }
                
                Spacer(minLength: 6)
                
                // Unfollow Button (overlaid to prevent navigation interference)
                unfollowButton
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            Task {
                await loadRelationshipStatus()
            }
        }
    }
    
    @ViewBuilder
    private var unfollowButton: some View {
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
                    Text("Unfollow")
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray5))
                        .cornerRadius(8)
                }
                .disabled(isProcessingUnfollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.easeInOut(duration: 0.15), value: buttonScale)
                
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
                .disabled(isProcessingUnfollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.easeInOut(duration: 0.15), value: buttonScale)
                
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
                self.relationshipStatus = .following // Default to following for this view
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // Immediate UI update for instant feedback
        await MainActor.run {
            isProcessingUnfollow = true
            self.relationshipStatus = .notFollowing
        }
        
        // Animation for button press
        withAnimation(.easeInOut(duration: 0.15)) {
            buttonScale = 0.95
        }
        
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        // Run API call in background
        Task.detached(priority: .userInitiated) {
            do {
                try await RelationshipService.shared.unfollow(userId: userId)
                
                await MainActor.run {
                    self.isProcessingUnfollow = false
                    
                    // Animation back
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Remove from following list
                    FriendsViewModel.shared.removeFollowingPerson(withId: self.profile.id)
                }
                
            } catch {
                await MainActor.run {
                    // Revert the UI change if the API call failed
                    self.relationshipStatus = .following
                    self.isProcessingUnfollow = false
                    
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Error haptic feedback
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        // Immediate UI update for instant feedback
        await MainActor.run {
            isProcessingUnfollow = true
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            self.relationshipStatus = isPrivate ? .pending : .following
        }
        
        // Animation for button press
        withAnimation(.easeInOut(duration: 0.15)) {
            buttonScale = 0.95
        }
        
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        // Run API call in background
        Task.detached(priority: .userInitiated) {
            do {
                let isPrivate = self.profile.privacy_settings?.is_private_account ?? false
                try await RelationshipService.shared.follow(userId: userId)
                
                await MainActor.run {
                    self.isProcessingUnfollow = false
                    
                    // Animation back
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                }
                
            } catch {
                await MainActor.run {
                    // Revert the UI change if the API call failed
                    self.relationshipStatus = .notFollowing
                    self.isProcessingUnfollow = false
                    
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Error haptic feedback
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }
}

// MARK: - Profile Image Preloading

extension FriendsView {
    private func preloadFriendsProfileImages() async {
        // Image preloading temporarily disabled - ImageCacheService was removed
        // This will be reimplemented when the new image caching system is ready
    }
}

// MARK: - Enhanced Person Card with Navigation
struct EnhancedPersonCardWithNavigation: View {
    let recommendedPerson: RecommendedPerson
    
    var body: some View {
        if let userID = UUID(uuidString: recommendedPerson.profile.id) {
            Button(action: {
                // This will be handled by the parent view's fullScreenCover
                // We need to post a notification to trigger the fullScreenCover
                NotificationCenter.default.post(
                    name: NSNotification.Name("NavigateToProfile"),
                    object: nil,
                    userInfo: ["userId": userID]
                )
            }) {
                cardContent
            }
            .buttonStyle(PlainButtonStyle())
        } else {
            cardContent
        }
    }
    
    private var cardContent: some View {
        ZStack {
            // Main card content (tappable for navigation)
            HStack(spacing: 12) {
                // Profile Avatar
                ProfileAvatar(avatarUrl: recommendedPerson.profile.avatar_url, size: 52)
                    .overlay(
                        RoundedRectangle(cornerRadius: 26)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                
                // User Info & Context (same as EnhancedPersonCard)
                userInfoSection
                
                Spacer(minLength: 6)
                
                // Placeholder for button space
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 80, height: 30)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
            
            // Follow Button (overlaid on top to prevent navigation)
            HStack {
                Spacer()
                followButton
                    .padding(.trailing, 12)
            }
        }
        .onAppear {
            if !hasLoadedInitialData {
                Task {
                    await loadInitialData()
                }
            }
        }
    }
    
    // MARK: - User Info Section
    private var userInfoSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Name and username as a compact block
            VStack(alignment: .leading, spacing: 2) {
                Text(recommendedPerson.profile.displayName ?? recommendedPerson.profile.username ?? "Unknown")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                if let username = recommendedPerson.profile.username {
                    Text("@\(username)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
    
    // MARK: - Follow Button
    @ViewBuilder
    private var followButton: some View {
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
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.easeInOut(duration: 0.15), value: buttonScale)
                
            case .notFollowing:
                Button(action: { 
                    Task { await handleFollowAction() }
                }) {
                    Text("Follow")
                        .appTextStyle(.secondary)
                        .foregroundColor(.white)
                        .frame(width: 88, height: 32)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                .disabled(isProcessingFollow)
                .allowsHitTesting(true)
                .scaleEffect(buttonScale)
                .animation(.easeInOut(duration: 0.15), value: buttonScale)
                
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
    
    // MARK: - State Variables
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isProcessingFollow = false
    @State private var isLoadingRelationship = false
    @State private var recentActivity: String?
    @State private var hasLoadedInitialData = false
    @State private var buttonScale: CGFloat = 1.0
    @State private var currentFollowTask: Task<Void, Never>?
    
    // MARK: - Data Loading
    
    private func loadInitialData() async {
        hasLoadedInitialData = true
        
        // Load relationship status and recent activity concurrently
        async let relationshipTask = loadRelationshipStatus()
        async let activityTask = loadRecentActivity()
        
        await (relationshipTask, activityTask)
    }
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: recommendedPerson.profile.id) else { return }
        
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
    
    private func loadRecentActivity() async {
        // Only load recent activity for certain contexts to improve performance
        switch recommendedPerson.context {
        case .recentlyActive:
            await loadLastListenedSong()
        case .popularCurator:
            await loadRecentReview()
        default:
            break
        }
    }
    
    private func loadLastListenedSong() async {
        do {
            let song = try await ListeningHistoryService.shared.fetchLastListenedSong(for: recommendedPerson.profile.id)
            await MainActor.run {
                if let song = song {
                    self.recentActivity = "Recently played: \(song.title)"
                }
            }
        } catch {
            // Ignore errors for recent activity
        }
    }
    
    private func loadRecentReview() async {
        do {
            let reviews = try await UnifiedReviewService.shared.fetchUserReviewsExcludingDiscoveries(
                userId: recommendedPerson.profile.id, 
                limit: 1, 
                offset: 0
            )
            await MainActor.run {
                if let review = reviews.first {
                    self.recentActivity = "Recently reviewed: \(review.title ?? "Unknown")"
                }
            }
        } catch {
            // Ignore errors for recent activity
        }
    }
    
    // MARK: - Actions
    
    private func handleFollowAction() async {
        // If already processing, cancel the current request
        if isProcessingFollow {
            await cancelFollowRequest()
            return
        }
        
        // Otherwise, start a new follow request
        await followUser()
    }
    
    private func cancelFollowRequest() async {
        // Cancel the current task
        currentFollowTask?.cancel()
        
        // Reset UI state
        await MainActor.run {
            isProcessingFollow = false
            relationshipStatus = .notFollowing
            
            withAnimation(.easeInOut(duration: 0.15)) {
                buttonScale = 1.0
            }
        }
        
        // Light haptic feedback for cancellation
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: recommendedPerson.profile.id) else { return }
        
        // PERF OPTIMIZATION: Immediate UI update for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            let isPrivate = recommendedPerson.profile.privacy_settings?.is_private_account ?? false
            self.relationshipStatus = isPrivate ? .pending : .following
        }
        
        // PERF OPTIMIZATION: Faster, snappier animation
        withAnimation(.easeInOut(duration: 0.15)) {
            buttonScale = 0.95
        }
        
        // PERF OPTIMIZATION: Lighter haptic for faster feel
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        // PERF OPTIMIZATION: Run API call in background without blocking UI
        currentFollowTask = Task.detached(priority: .userInitiated) {
            do {
                let isPrivate = self.recommendedPerson.profile.privacy_settings?.is_private_account ?? false
                try await RelationshipService.shared.follow(userId: userId)
                
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                await MainActor.run {
                    self.isProcessingFollow = false
                    
                    // PERF OPTIMIZATION: Quick animation back
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Don't remove the card immediately - let it stay so user can unfollow
                    // The card will be removed when they navigate away and come back
                }
                
            } catch {
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                await MainActor.run {
                    // Revert the UI change if the API call failed
                    self.relationshipStatus = .notFollowing
                    self.isProcessingFollow = false
                    
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Error haptic feedback
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: recommendedPerson.profile.id) else { return }
        
        // PERF OPTIMIZATION: Immediate UI update for instant feedback
        await MainActor.run {
            isProcessingFollow = true
            self.relationshipStatus = .notFollowing
        }
        
        // PERF OPTIMIZATION: Faster, snappier animation
        withAnimation(.easeInOut(duration: 0.15)) {
            buttonScale = 0.95
        }
        
        // PERF OPTIMIZATION: Lighter haptic for faster feel
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        // PERF OPTIMIZATION: Run API call in background without blocking UI
        Task.detached(priority: .userInitiated) {
            do {
                try await RelationshipService.shared.unfollow(userId: userId)
                
                await MainActor.run {
                    self.isProcessingFollow = false
                    
                    // PERF OPTIMIZATION: Quick animation back
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                }
                
                // Don't refresh the recommendations list - keep the card visible
                // The card will naturally disappear when the user navigates away and back
                
            } catch {
                await MainActor.run {
                    // Revert the UI change if the API call failed
                    self.relationshipStatus = .following
                    self.isProcessingFollow = false
                    
                    withAnimation(.easeInOut(duration: 0.15)) {
                        buttonScale = 1.0
                    }
                    
                    // Error haptic feedback
                    let notificationFeedback = UINotificationFeedbackGenerator()
                    notificationFeedback.notificationOccurred(.error)
                }
            }
        }
    }
}

#Preview {
    FriendsView()
        .environmentObject(AuthViewModel())
} 