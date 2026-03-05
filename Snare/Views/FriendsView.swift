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
    @State private var showInviteShareSheet: Bool = false
    @StateObject private var router = SnareRouter()

    enum FriendsTab: String, CaseIterable {
        case peopleToFollow = "Suggested Followers"
        case following = "Following"
    }

    // MARK: - Custom Search Bar in Nav
    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField("Search people...", text: $searchText)
                .textFieldStyle(.plain)
                .disableAutocorrection(true)
                .autocapitalization(.none)
                .submitLabel(.search)
                .onSubmit {
                    Task { await performSearch(query: searchText) }
                }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(.systemGray5))
        .cornerRadius(10)
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            ZStack {
                AppColors.background.ignoresSafeArea()
            VStack(spacing: 0) {
                // Top search + add contacts header
                HStack(spacing: 10) {
                    searchBar
                        .layoutPriority(1)
                    addFriendsButtonView
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 2)
                .frame(maxWidth: .infinity)
                // Tab Selector
                tabSelector

                // Tab Content with Swipe Navigation
                TabView(selection: $selectedTab) {
                    // Suggested Followers Tab
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            peopleToFollowContent
                        }
                        .padding(.top, 2)
                    }
                    .tag(FriendsTab.peopleToFollow)

                    // Following Tab
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            followingContent
                        }
                        .padding(.top, 2)
                    }
                    .tag(FriendsTab.following)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                .animation(.snareNavigation, value: selectedTab)
                .onChange(of: selectedTab) { newTab in
                    // This ensures the tab selector stays in sync with swipe navigation
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .refreshable {
                // PERF OPTIMIZATION: Use force refresh for pull-to-refresh
                await viewModel.refreshAll(forceRefresh: true)
            }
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
            .navigationDestination(for: SnareDestination.self) { destination in
                SnareDestinationResolver(destination: destination)
                    .environmentObject(authViewModel)
            }
            .sheet(isPresented: $showAllSuggested) {
                PeopleToFollowListView(recommendedPeople: viewModel.recommendedPeople)
                    .environmentObject(authViewModel)
            }
            .sheet(isPresented: $showAllUsers) {
                AllUsersListView()
                    .environmentObject(authViewModel)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateToProfile"))) { notification in
                // Only handle navigation if no modals are currently active
                if !showAllSuggested && !showAllUsers {
                    if let userId = notification.userInfo?["userId"] as? UUID {
                        router.push(.userProfile(userId))
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ReturnFromProfile"))) { _ in
                // Refresh recommendations when returning from profile to ensure followed users are removed
                Task {
                    await viewModel.refreshAll(forceRefresh: true)
                }
            }
            .sheet(isPresented: $showInviteShareSheet) {
                ContactsInviteSheet()
                    .presentationDetents([.large])
            }
            }
        }
    }

    // MARK: - Tab Selector
    private var tabSelector: some View {
        HStack(spacing: 0) {
            ForEach(FriendsTab.allCases, id: \.self) { tab in
                Button(action: {
                    withAnimation(.snareNavigation) {
                        selectedTab = tab
                    }
                }) {
                    VStack(spacing: 4) {
                        Text(tab.rawValue)
                            .appTextStyle(selectedTab == tab ? .body : .secondary)
                            .foregroundColor(.primary)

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
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    // MARK: - People to Follow Content
    private var peopleToFollowContent: some View {
        VStack(spacing: 0) {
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

    // MARK: - Add Friends Button View
    @ViewBuilder
    private var addFriendsButtonView: some View {
        if FeatureFlags.enableContactsInvite {
            Button(action: {
                Analytics.shared.capture(.contactsInviteOpened)
                showInviteShareSheet = true
            }) {
                Image(systemName: "person.badge.plus")
            }
            .accessibilityLabel("Add Friends")
        }
    }

    // MARK: - Following Content
    private var followingContent: some View {
        VStack(spacing: 0) {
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

    // MARK: - Loading Section
    private var loadingSection: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
                .padding(.top, 40)

            Text("Finding people for you...")
                .appTextStyle(.body)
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
                .appTextStyle(.body)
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
                .appTextStyle(.headline)
                .foregroundColor(.primary)

            Text(error)
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Button("Try Again") {
                Task {
                    await viewModel.refreshAll()
                }
            }
            .appTextStyle(.body)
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
                LazyVStack(spacing: 0) {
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
                                router.push(.userProfile(userID))
                            }) {
                                SearchResultCard(profile: profile)
                            }
                            .buttonStyle(PlainButtonStyle())
                        } else {
                            SearchResultCard(profile: profile)
                        }
                    }
                }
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
                .appTextStyle(.body)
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
                .appTextStyle(.headline)
                .foregroundColor(.primary)

            Text(error)
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Button("Try Again") {
                Task {
                    await performSearch(query: searchText)
                }
            }
            .appTextStyle(.body)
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
            // Header with count
            HStack {
                Text("People to follow")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)

                Spacer()

                Button("See All") {
                    showAllSuggested = true
                }
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 2)

            LazyVStack(spacing: 0) {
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
            .padding(.bottom, 8)
        }
    }

    // MARK: - Following Section
    private var followingSection: some View {
        VStack(spacing: 0) {
            // Header with count
            HStack {
                Text("You follow \(viewModel.followingPeople.count) people")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 2)

            // Following people list
            LazyVStack(spacing: 0) {
                ForEach(viewModel.followingPeople) { profile in
                    if let userID = UUID(uuidString: profile.id) {
                        FollowingUserCard(profile: profile, onTap: {
                            router.push(.userProfile(userID))
                        })
                    } else {
                        FollowingUserCard(profile: profile, onTap: {})
                    }
                }
            }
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
                .appTextStyle(.headline)
                .foregroundColor(.primary)

            Text("Start following people to see their activity and discover new music together")
                .appTextStyle(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button("Find People to Follow") {
                withAnimation(.snareStateChange) {
                    selectedTab = .peopleToFollow
                }
            }
            .appTextStyle(.body)
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.blue)
            .cornerRadius(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - No Search Results Section
    private var noSearchResultsSection: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
                .padding(.top, 40)

            Text("No results found")
                .appTextStyle(.headline)
                .foregroundColor(.primary)

            Text("Try searching with a different name or username")
                .appTextStyle(.secondary)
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
                    .appTextStyle(.headline)
                    .foregroundColor(.primary)

                Text("You're already following everyone we can recommend. Great job building your network!")
                    .appTextStyle(.body)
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
                    .appTextStyle(.headline)
                    .foregroundColor(.primary)

                Text("There are \(viewModel.availableUsersCount) people you could follow, but we're having trouble loading them right now.")
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }

            Button("Refresh") {
                Task {
                    await viewModel.refreshAll()
                }
            }
            .appTextStyle(.body)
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

                // Analytics: Search performed
                Analytics.shared.capture(.searchPerformed, properties: [
                    "query_length": query.count,
                    "results_count": profiles.count,
                    "search_type": "users"
                ])
            }
        } catch {
            await MainActor.run {
                self.searchError = "Search failed: \(error.localizedDescription)"
                self.isSearching = false
            }
        }
    }
}

// SearchResultCard, FollowingUserCard, and EnhancedPersonCardWithNavigation
// extracted to FriendsComponents/

// MARK: - Profile Image Preloading

extension FriendsView {
    func preloadFriendsProfileImages() async {
        // Image preloading temporarily disabled - ImageCacheService was removed
        // This will be reimplemented when the new image caching system is ready
    }
}

#Preview {
    FriendsView()
        .environmentObject(AuthViewModel())
}
