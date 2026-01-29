import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct DiscoverView: View {
    @ObservedObject private var viewModel = DiscoverViewModel.shared
    @ObservedObject private var scenarioService = ScenarioService.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showAllScenarios = false
    @State private var selectedProfileForNavigation: UUID? = nil
    @State private var selectedScenarioForResults: Scenario? = nil
    @State private var selectedScenarioForSubmission: Scenario? = nil
    @State private var selectedScenarioForVoting: Scenario? = nil
    @State private var selectedScenarioForOwnerReview: Scenario? = nil
    // Scenarios-only feed state
    @State private var scenariosFeed: [ScenarioWithStats] = []
    @State private var isLoadingScenariosFeed: Bool = true
    @State private var scenariosFeedError: String? = nil
    @State private var isFetchingScenariosFeed: Bool = false
    @State private var lastScenariosFetchAt: Date? = nil
    
    // Friends carousel dependencies (same as HomeView)
    @StateObject private var homeViewCache = HomeViewCacheManager.shared
    @StateObject private var newMusicService = NewMusicIndicatorService.shared
    @StateObject private var followingMusicVM = FollowingMusicViewModel()
    
    // Friend suggestions
    @ObservedObject private var friendsViewModel = FriendsViewModel.shared
    @State private var showAllSuggested = false
    
    // Unified loading state for coordinated data loading
    @State private var isFriendsDataLoaded: Bool = false
    @State private var hasCompletedInitialLoad: Bool = false



    
    var body: some View {
        NavigationView {
            ZStack {
                AppColors.background.ignoresSafeArea(edges: .top)
                
                VStack(spacing: 0) {
                    // Search bar at top
                    searchBarSection
                        .background(AppColors.background)
                        .zIndex(1)
                        .padding(.bottom, 12)
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if viewModel.showingSearch {
                                searchSection
                            } else {
                                // Main content (no extra top spacing under search)
                                mainContent
                            }
                        }
                    }
                    .background(Color.clear) // Prevent gray overlay during refresh
                    .refreshable {
                        // Pull-to-refresh should always fetch the latest data
                        await viewModel.refreshContent(force: true)
                        // Also refresh scenarios feed
                        await loadScenariosFeed()
                        // Refresh friend suggestions
                        await FriendsViewModel.shared.refreshAll(forceRefresh: true)
                        // Refresh following users and prefetch avatars
                        let users = await HomeViewCacheManager.shared.getFollowingUsers()
                        await NewMusicIndicatorService.shared.quickUpdateIndicators()
                        await MainActor.run {
                            if PerformanceFeatures.enableAvatarPrefetch {
                                AvatarPrefetcher.shared.prefetchFirst(users: users, count: 8)
                            }
                            // CRITICAL: Update presented users on pull-to-refresh
                            if !users.isEmpty {
                                HomeViewCacheManager.shared.presentedFollowingUsers = users
                            }
                        }
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $selectedScenarioForResults) { scenario in
            ScenarioResultsView(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForSubmission) { scenario in
            ScenarioSubmissionSheet(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForVoting) { scenario in
            ScenarioSubmissionsView(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForOwnerReview) { scenario in
            ScenarioOwnerReviewView(scenario: scenario)
        }
        .sheet(isPresented: $showAllScenarios) {
            AllScenariosView()
        }
        .sheet(isPresented: $showAllSuggested) {
            PeopleToFollowListView(recommendedPeople: friendsViewModel.recommendedPeople)
                .environmentObject(authViewModel)
        }
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
                .environmentObject(authViewModel)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateToProfile"))) { notification in
            // Handle profile navigation from friend suggestion cards
            if let userId = notification.userInfo?["userId"] as? UUID {
                selectedProfileForNavigation = userId
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ReturnFromProfile"))) { _ in
            // Refresh friend suggestions when returning from profile to ensure followed users are updated
            Task {
                await friendsViewModel.refreshAll(forceRefresh: true)
            }
        }
        // Full-screen cover for the swipeable Recent Plays "story" experience (same as HomeView)
        .fullScreenCover(item: Binding(
            get: { followingMusicVM.selectedUser },
            set: { followingMusicVM.selectedUser = $0 }
        )) { profile in
            let avatarUsers = homeViewCache.presentedFollowingUsers.isEmpty ? homeViewCache.cachedFollowingUsers : homeViewCache.presentedFollowingUsers
            RecentPlaysStoryView(initialProfile: profile, followingUsers: avatarUsers)
                .environmentObject(authViewModel)
                // Prevent accidental pull-down dismissal while swiping horizontally
                .interactiveDismissDisabled()
        }
        // Top Songs sheet removed from Discover for now
        .onAppear {
            // SEAMLESS PROFILE LOADING: Preload profile images for discover page
            Task {
                // Preload profile images for search results and popular users
                await preloadDiscoverProfileImages()
                
                // Ensure following users are loaded and avatars prefetched for instant display
                let users = await HomeViewCacheManager.shared.getFollowingUsers()
                await MainActor.run {
                    // Prefetch avatars for immediate display
                    if PerformanceFeatures.enableAvatarPrefetch {
                        AvatarPrefetcher.shared.prefetchFirst(users: users, count: 8)
                    }
                    // CRITICAL: Always ensure both cached and presented users are populated
                    // This fixes the issue where the carousel shows skeleton because presentedFollowingUsers is empty
                    if !users.isEmpty {
                        // Update cachedFollowingUsers if empty
                        if HomeViewCacheManager.shared.cachedFollowingUsers.isEmpty {
                            HomeViewCacheManager.shared.cachedFollowingUsers = users
                        }
                        // Always update presentedFollowingUsers for the carousel to show avatars
                        HomeViewCacheManager.shared.presentedFollowingUsers = users
                    }
                }
            }
            
            // Coordinated initial load: Load all data sources in parallel
            if !hasCompletedInitialLoad {
                Task {
                    await performInitialLoad()
                }
            } else {
                // Subsequent visits: refresh in background without blocking UI
                Task.detached(priority: .background) {
                    await refreshAllDataInBackground()
                }
            }
            
            // NOTE: Notification permissions are now handled in dedicated onboarding step
        }
        // Do not auto-open voting after submission; button will reflect new state
        // Listen for listening-history sync events (e.g. triggered from Home tab or background sync)
        .onReceive(NotificationCenter.default.publisher(for: .listeningHistorySynced)) { _ in
            Task {
                await viewModel.refreshContent(force: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ScenariosUpdated)) { _ in
            Task {
                await loadScenariosFeed()
            }
        }

    }
    
    private var searchBarSection: some View {
        VStack(spacing: 20) {
            // Search bar
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .appTextStyle(.body)
                    .foregroundColor(.gray)
                
                TextField("Search songs, albums, artists, people...", text: $viewModel.searchText)
                    .appTextStyle(.body)
                    .onChange(of: viewModel.searchText) { newValue in
                        viewModel.showingSearch = !newValue.isEmpty
                    }
                
                if !viewModel.searchText.isEmpty {
                    Button(action: {
                        viewModel.searchText = ""
                        viewModel.showingSearch = false
                        viewModel.searchResults = []
                        viewModel.userSearchResults = []
                        viewModel.albumSearchResults = []
                        viewModel.artistSearchResults = []
                        viewModel.unifiedSearchResults = []
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .appTextStyle(.body)
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.1))
            )
            .padding(.horizontal, 12)
            .padding(.top, 0)
            .padding(.bottom, 8)
        }
    }
    
    private var searchSection: some View {
        VStack(spacing: 20) {
            if viewModel.isSearching {
                ProgressView().padding(.top, 40)
            } else {
                
                Picker("Filter", selection: $viewModel.searchFilter) {
                    ForEach(DiscoverViewModel.SearchFilter.allCases, id: \.self) { scope in
                        Text(scope.rawValue).tag(scope)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding(.horizontal, 20)

                if viewModel.unifiedSearchResults.isEmpty && viewModel.userSearchResults.isEmpty && !viewModel.searchText.isEmpty {
                    emptyResultsView(for: .all)
                } else {
                    if viewModel.searchFilter == .all || viewModel.searchFilter == .people {
                        if !viewModel.userSearchResults.isEmpty {
                            peopleResultsList
                        }
                    }
                    if viewModel.searchFilter == .all || viewModel.searchFilter == .music {
                        // Unified search results
                        if !viewModel.unifiedSearchResults.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Top Results")
                                    .font(.headline)
                                    .fontWeight(.semibold)
                                    .padding(.horizontal, 20)
                                
                                unifiedSearchResultsList
                            }
                        }
                    }
                }
            }
        }
    }
    
    private var unifiedSearchResultsList: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
            ForEach(viewModel.unifiedSearchResults) { result in
                UnifiedGridCardView(result: result)
                    .environmentObject(authViewModel)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    @ViewBuilder
    private func destinationView(for result: DiscoverViewModel.UnifiedSearchResult) -> some View {
        switch result {
        case .song(let song):
            NewSongDetailView(song: song)
        case .album(let album):
            AlbumDetailView(album: album)
        case .artist(let artistName):
            ArtistDetailView(artistName: artistName)
        }
    }
    
    private var peopleResultsList: some View {
        VStack {
            ForEach(viewModel.userSearchResults) { user in
                Button(action: {
                    if let userId = UUID(uuidString: user.id) {
                        selectedProfileForNavigation = userId
                    }
                }) {
                    UserRowView(user: user)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    private func emptyResultsView(for scope: DiscoverViewModel.SearchFilter) -> some View {
        let (imageName, message): (String, String) = {
            switch scope {
            case .music:
                return ("music.note.list", "Try searching for different keywords")
            case .people:
                return ("person.3.fill", "Try searching for a different username")
            case .all:
                return ("magnifyingglass", "Try searching for something else")
            }
        }()

        return VStack(spacing: 16) {
            Image(systemName: imageName)
                .appTextStyle(.display)
                .foregroundColor(.gray.opacity(0.5))
            
            Text("No results found")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundColor(Color.primary)
            
            Text(message)
                .appTextStyle(.secondary)
                .foregroundColor(.gray)
        }
        .padding(.top, 60)
    }
    
    @ViewBuilder
    private var mainContent: some View {
        VStack(spacing: 16) {
            if isInitialDiscoverLoading {
                initialLoadingView
            } else {
                // Friends carousel at the top
                friendsCarouselSection
                
                // People to Follow section
                peopleToFollowSection

                VStack(spacing: 0) {
                    // Scenarios header
                    HStack {
                        Text("Scenarios")
                            .appTextStyle(.sectionTitle)
                            .foregroundColor(.primary)
                        Spacer()
                        Button("See all") { showAllScenarios = true }
                            .appTextStyle(.secondary)
                            .foregroundColor(AppColors.accent)
                    }
                    .padding(.horizontal, 20)

                    // Scenarios feed below (no spacing)
                    scenariosOnlyFeed
                }

                Color.clear.frame(height: 20)
            }
        }
    }
    
    // MARK: - People to Follow Section
    @ViewBuilder
    private var peopleToFollowSection: some View {
        if !friendsViewModel.recommendedPeople.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                // Section header
                HStack {
                    Text("People to Follow")
                        .appTextStyle(.sectionTitle)
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Button("See All") {
                        showAllSuggested = true
                    }
                    .appTextStyle(.secondary)
                    .foregroundColor(AppColors.accent)
                }
                .padding(.horizontal, 20)
                
                // People cards - show first 5
                LazyVStack(spacing: 0) {
                    let sorted = friendsViewModel.recommendedPeople.sorted { lhs, rhs in
                        let lhsHasAvatar = !(lhs.profile.avatar_url ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        let rhsHasAvatar = !(rhs.profile.avatar_url ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        if lhsHasAvatar != rhsHasAvatar { return lhsHasAvatar && !rhsHasAvatar }
                        let lName = lhs.profile.displayName ?? lhs.profile.username ?? ""
                        let rName = rhs.profile.displayName ?? rhs.profile.username ?? ""
                        return lName.localizedCaseInsensitiveCompare(rName) == .orderedAscending
                    }
                    
                    ForEach(Array(sorted.prefix(5))) { recommendedPerson in
                        EnhancedPersonCardWithNavigation(recommendedPerson: recommendedPerson)
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(.bottom, 8)
        } else if friendsViewModel.isLoading {
            // Loading state
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("People to Follow")
                        .appTextStyle(.sectionTitle)
                        .foregroundColor(.primary)
                    Spacer()
                }
                .padding(.horizontal, 20)
                
                HStack {
                    Spacer()
                    ProgressView()
                        .padding(.vertical, 20)
                    Spacer()
                }
            }
        }
    }
    
    // Friends carousel section for discover page
    private var friendsCarouselSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Section header
            HStack {
                Text("Listening History")
                    .appTextStyle(.sectionTitle)
                    .foregroundColor(.primary)
                    .padding(.horizontal, 20)
                Spacer()
            }
            
            // Friends avatar carousel (always on for Discover)
            HomeAvatarCarousel(
                homeViewCache: homeViewCache,
                newMusicService: newMusicService,
                followingMusicVM: followingMusicVM
            )
            .environmentObject(authViewModel)
            // Remove default top padding inside carousel
            .padding(.top, 0)
            .onAppear {
                // Ensure avatars are prefetched when carousel appears
                Task {
                    let users = await HomeViewCacheManager.shared.getFollowingUsers()
                    await MainActor.run {
                        if PerformanceFeatures.enableAvatarPrefetch {
                            AvatarPrefetcher.shared.prefetchFirst(users: users, count: 8)
                        }
                        // CRITICAL: Always ensure presented users are set for the carousel
                        if !users.isEmpty {
                            HomeViewCacheManager.shared.presentedFollowingUsers = users
                        }
                    }
                }
            }
        }
    }
    
}

// MARK: - Scenarios-only feed
extension DiscoverView {
    private var isInitialDiscoverLoading: Bool {
        // Unified loading check: wait for ALL data sources before showing content
        // This prevents layout glitches during first-time onboarding
        let isAnyLoading = viewModel.isLoading || isLoadingScenariosFeed || !isFriendsDataLoaded
        let hasNoContent = scenariosFeed.isEmpty && homeViewCache.presentedFollowingUsers.isEmpty
        let isFirstLoad = !hasCompletedInitialLoad
        
        return isFirstLoad && isAnyLoading && hasNoContent && !viewModel.showingSearch
    }

    private var initialLoadingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle())
            Text("Loading Discover…")
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 80)
    }

    private var scenariosOnlyFeed: some View {
        Group {
            if isLoadingScenariosFeed {
                VStack { 
                    ProgressView("Loading scenarios...").padding()
                    #if DEBUG
                    Text("[Discover] Scenarios loading...")
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                    #endif
                }
            } else if let err = scenariosFeedError {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle").font(.title).foregroundColor(.orange)
                    Text(err).appTextStyle(.secondary).foregroundColor(.secondary)
                    Button("Try Again") { Task { await loadScenariosFeed() } }
                        .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 20)
            } else {
                LazyVStack(spacing: 16) {
                    ForEach(scenariosFeed, id: \.scenario.id) { scenarioWithStats in
                        AllScenariosCard(
                            scenarioWithStats: scenarioWithStats,
                            onViewResults: { scenario in
                                selectedScenarioForResults = scenario
                            },
                            onSubmitSong: { scenario in
                                selectedScenarioForSubmission = scenario
                            },
                            onVoteSongs: { scenario in
                                // After submission, go to ScenarioDetailView per spec
                                selectedScenarioForResults = scenario
                            },
                            onPickWinner: { scenario in
                                selectedScenarioForOwnerReview = scenario
                            }
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
        }
    }

    /// Coordinated initial load that waits for all data sources
    private func performInitialLoad() async {
        #if DEBUG
        print("[Discover] Starting coordinated initial load...")
        #endif
        
        // Load all data sources in parallel
        await withTaskGroup(of: Void.self) { group in
            // Load discover content
            group.addTask {
                await self.viewModel.refreshContent(force: true)
            }
            
            // Load scenarios
            group.addTask {
                await self.loadScenariosFeed()
            }
            
            // Load friends data with avatar prefetching
            group.addTask {
                let users = await HomeViewCacheManager.shared.getFollowingUsers()
                await NewMusicIndicatorService.shared.quickUpdateIndicators()
                
                // Prefetch avatars for the first 8 users to ensure they load quickly
                await MainActor.run {
                    if PerformanceFeatures.enableAvatarPrefetch {
                        AvatarPrefetcher.shared.prefetchFirst(users: users, count: 8)
                    }
                    // CRITICAL: Always set both cached and presented users
                    if !users.isEmpty {
                        if HomeViewCacheManager.shared.cachedFollowingUsers.isEmpty {
                            HomeViewCacheManager.shared.cachedFollowingUsers = users
                        }
                        // Always update presented users for carousel display
                        HomeViewCacheManager.shared.presentedFollowingUsers = users
                    }
                    self.isFriendsDataLoaded = true
                }
            }
            
            // Load friend suggestions
            group.addTask {
                await self.friendsViewModel.loadInitialData()
            }
        }
        
        // Mark initial load as complete
        await MainActor.run {
            self.hasCompletedInitialLoad = true
        }
        
        #if DEBUG
        print("[Discover] Coordinated initial load complete")
        #endif
    }
    
    /// Background refresh for subsequent visits
    private func refreshAllDataInBackground() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.viewModel.refreshContent(force: true)
            }
            
            group.addTask {
                await self.loadScenariosFeed()
            }
            
            group.addTask {
                let users = await HomeViewCacheManager.shared.getFollowingUsers()
                await NewMusicIndicatorService.shared.quickUpdateIndicators()
                
                // Prefetch avatars when refreshing
                await MainActor.run {
                    if PerformanceFeatures.enableAvatarPrefetch {
                        AvatarPrefetcher.shared.prefetchFirst(users: users, count: 8)
                    }
                    // Ensure presented users are updated
                    if !users.isEmpty {
                        HomeViewCacheManager.shared.presentedFollowingUsers = users
                    }
                }
            }
            
            // Refresh friend suggestions
            group.addTask {
                await FriendsViewModel.shared.refreshAll(forceRefresh: false)
            }
        }
    }
    
    private func loadScenariosFeed() async {
        // Basic guard: avoid overlapping fetches and honor a short TTL (15s)
        if isFetchingScenariosFeed { return }
        if let last = lastScenariosFetchAt, Date().timeIntervalSince(last) < 15, !scenariosFeed.isEmpty { return }

        await MainActor.run {
            isFetchingScenariosFeed = true
            isLoadingScenariosFeed = true
            scenariosFeedError = nil
        }
        do {
            #if DEBUG
            print("[Discover] Fetching scenarios feed...")
            #endif
            let scenarios = try await scenarioService.fetchScenarioTimeline(limit: 30, windowDays: 30)
            await MainActor.run {
                self.scenariosFeed = scenarios
                self.isLoadingScenariosFeed = false
                self.isFetchingScenariosFeed = false
                self.lastScenariosFetchAt = Date()
                #if DEBUG
                print("[Discover] Loaded scenarios: \(scenarios.count)")
                #endif
            }
        } catch {
            // Ignore task cancellations during refresh to prevent scary error UI
            if let urlError = error as? URLError, urlError.code == .cancelled || error is CancellationError {
                await MainActor.run {
                    self.isLoadingScenariosFeed = false
                    self.isFetchingScenariosFeed = false
                    // Keep existing feed and do not surface an error
                }
            } else {
                await MainActor.run {
                    self.scenariosFeedError = "Failed to load scenarios: \(error.localizedDescription)"
                    self.isLoadingScenariosFeed = false
                    self.isFetchingScenariosFeed = false
                    #if DEBUG
                    print("[Discover] Failed to load scenarios: \(error)")
                    #endif
                }
            }
        }
    }
}





// ScrollOffsetPreferenceKey is defined in HomeView.swift and shared across views

// MARK: - Profile Image Preloading

extension DiscoverView {
    private func preloadDiscoverProfileImages() async {
        // ProfileAvatar with Kingfisher handles caching automatically
        // No manual preloading needed since KFImage manages cache efficiently
    }
}

// NOTE: Notification permission logic moved to dedicated NotificationPermissionView

// (Removed unused EnhancedSectionHeader, EnhancedAlbumCard, EnhancedTastemakerCard, TopSongsSheet)

// AllScenariosView moved to Views/Scenarios/AllScenariosView.swift

// AllScenariosCard moved to Views/Scenarios/AllScenariosCard.swift
/* struct AllScenariosCard: View {
    let scenarioWithStats: ScenarioWithStats
    let onViewResults: ((Scenario) -> Void)?
    let onSubmitSong: ((Scenario) -> Void)?
    let onVoteSongs: ((Scenario) -> Void)?
    let onPickWinner: ((Scenario) -> Void)?
    @State private var ownerProfile: Profile? = nil
    @State private var isLoadingOwner: Bool = false
    @State private var isExpanded: Bool = false
    @State private var recentParticipants: [Profile] = []
    @State private var participantCount: Int = 0
    @State private var showDetail: Bool = false

    // MARK: - Style A helpers
    private var isEndingSoon: Bool {
        return !scenarioWithStats.isExpired && scenarioWithStats.timeRemaining > 0 && scenarioWithStats.timeRemaining < 3 * 3600
    }

    private var statusText: String {
        if scenarioWithStats.isExpired { return "Completed" }
        if isEndingSoon { return "Ending soon" }
        if scenarioWithStats.timeRemaining > 0 { return "Active" }
        return "Expired"
    }
    
    private var statusColor: Color {
        if scenarioWithStats.isExpired { return .green }
        if isEndingSoon { return .orange }
        if scenarioWithStats.timeRemaining > 0 { return .blue }
        return .gray
    }

    private var timeRemainingText: String? {
        guard !scenarioWithStats.isExpired && scenarioWithStats.timeRemaining > 0 else { return nil }
        let seconds = Int(scenarioWithStats.timeRemaining)
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3600
        let minutes = (seconds % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h left" }
        if hours > 0 { return "\(hours)h \(minutes)m left" }
        return "\(minutes)m left"
    }
    
    // Palantir style: neutral palette, minimal accents
    
    var body: some View {
        Group {
            if scenarioWithStats.isExpired {
                EndedScenarioPlaylistCard(
                    scenarioWithStats: scenarioWithStats,
                    onViewResults: { onViewResults?(scenarioWithStats.scenario) },
                    onPickWinner: {
                        if let onPickWinner = onPickWinner {
                            onPickWinner(scenarioWithStats.scenario)
                        } else {
                            onVoteSongs?(scenarioWithStats.scenario)
                        }
                    }
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
            // Header: Poster avatar + display name + time remaining
            HStack(alignment: .center, spacing: 10) {
                if let ownerId = scenarioWithStats.scenario.ownerId {
                    if let profile = ownerProfile {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 26, userId: profile.id)
                        Text(profile.displayName ?? profile.username ?? "")
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    } else {
                        ProfileAvatar(avatarUrl: nil, size: 26, userId: ownerId)
                    }
                }
                Spacer()
                if let remaining = timeRemainingText {
                    Text(remaining)
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                        .fontWeight(.medium)
                }
            }

            // Editorial scenario text with accent line
            HStack(alignment: .top, spacing: 12) {
                Rectangle()
                    .fill(Color.secondary.opacity(0.3))
                    .frame(width: 2)
                    .frame(minHeight: 60)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(scenarioWithStats.scenario.description)
                        .font(.system(size: 20, weight: .medium))
                        .lineSpacing(3)
                        .foregroundColor(Color(.label))
                        .lineLimit(isExpanded ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    if scenarioWithStats.scenario.description.count > 140 {
                        Button(action: { 
                            withAnimation(.easeInOut(duration: 0.2)) { 
                                isExpanded.toggle() 
                            }
                        }) {
                            Text(isExpanded ? "See less" : "See more")
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                                .fontWeight(.medium)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .padding(.vertical, 4)
            .padding(.bottom, 12)

            // Social proof: participant avatars + count
            if !recentParticipants.isEmpty {
                HStack(spacing: 8) {
                    // Overlapping avatar stack
                    HStack(spacing: -8) {
                        ForEach(Array(recentParticipants.prefix(4).enumerated()), id: \.offset) { index, participant in
                            ProfileAvatar(avatarUrl: participant.avatar_url, size: 24, userId: participant.id)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color(.systemBackground), lineWidth: 1.5)
                                )
                                .zIndex(Double(4 - index))
                        }
                    }
                    
                    Text(participantCountText)
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                        .fontWeight(.medium)
                    
                    Spacer()
                }
            }
            
            // Clean action buttons (submit/vote when active; results when ended)
            if scenarioWithStats.isExpired {
                primaryButton(title: "View Results", icon: "trophy") { onViewResults?(scenarioWithStats.scenario) }
            } else {
                if scenarioWithStats.canSubmit {
                    // Avoid duplicate CTA; owner's overlay button covers this
                } else if scenarioWithStats.canVote {
                    primaryButton(title: "Vote & View Songs", icon: "hand.thumbsup") { onVoteSongs?(scenarioWithStats.scenario) }
                } else {
                    primaryButton(title: "View Songs", icon: "music.note.list") { onVoteSongs?(scenarioWithStats.scenario) }
                }
            }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.tertiarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.secondary.opacity(0.12), lineWidth: 0.5)
                )
                .overlay(alignment: .bottomTrailing) {
                    // Bottom right action buttons
                    if let currentUserId = AuthService.shared.session?.user.id.uuidString,
                       let ownerId = scenarioWithStats.scenario.ownerId,
                       currentUserId.lowercased() == ownerId.lowercased() {
                        // User's own scenario - always show view submissions
                        Button(action: { onVoteSongs?(scenarioWithStats.scenario) }) {
                            Text("View Submissions (\(scenarioWithStats.submissionCount))")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.trailing, 16)
                        .padding(.bottom, 16)
                    } else {
                        // Someone else's scenario
                        if scenarioWithStats.canSubmit {
                            Button(action: { 
                                onSubmitSong?(scenarioWithStats.scenario)
                            }) {
                                Text("+ Submit Song")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(.trailing, 16)
                            .padding(.bottom, 16)
                        } else if scenarioWithStats.isExpired {
                            Button(action: { onViewResults?(scenarioWithStats.scenario) }) {
                                HStack(spacing: 4) {
                                    Text("View Results")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.secondary)
                                    Image(systemName: "trophy")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(.trailing, 16)
                            .padding(.bottom, 16)
                        }
                    }
                }
                // No colored accents; keep it monochrome and structured
                .task { 
                    await loadOwnerProfileIfNeeded()
                    await loadParticipants()
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            #endif
            print("[Scenarios][AllScenariosCard] tap detected scenario_id=\(scenarioWithStats.scenario.id) expired=\(scenarioWithStats.isExpired)")
            showDetail = true
        }
        .sheet(isPresented: $showDetail) {
            ScenarioDetailView(scenarioWithStats: scenarioWithStats)
                .onAppear {
                    print("[Scenarios][AllScenariosCard] presenting ScenarioDetailView id=\(scenarioWithStats.scenario.id)")
                }
        }
    }

    private var participantCountText: String {
        if participantCount <= 1 { return "1 person joined" }
        // Check if any participants are friends (simplified for now)
        return "\(participantCount) people joined"
    }

    // MARK: - Clean Action Buttons
    private func primaryButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(.tertiarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.secondary.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private func secondaryButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
                .fontWeight(.medium)
        }
        .buttonStyle(PlainButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private func loadOwnerProfileIfNeeded() async {
        guard !isLoadingOwner else { return }
        let scenario = scenarioWithStats.scenario
        guard scenario.type == .user, let ownerId = scenario.ownerId, !ownerId.isEmpty else { return }
        isLoadingOwner = true
        defer { isLoadingOwner = false }
        do {
            let profile = try await ProfileService.shared.fetchUserProfile(userId: ownerId)
            await MainActor.run { self.ownerProfile = profile }
        } catch {
            // Silently ignore; purely decorative
        }
    }

    private func loadParticipants() async {
        // For now, use submission count as participant count
        // In a real implementation, this would fetch recent submitters
        await MainActor.run {
            participantCount = scenarioWithStats.submissionCount
            // Simulate some participants for demo (remove in production)
            if participantCount > 0 {
                // This would be replaced with actual participant data
                recentParticipants = []
            }
        }
    }
}

// MARK: - Ended Scenario Card (Playlist-style preview)
private struct EndedScenarioPlaylistCard: View {
    let scenarioWithStats: ScenarioWithStats
    let onViewResults: (() -> Void)?
    let onPickWinner: (() -> Void)?
    
    @State private var previewSong: Song? = nil
    @State private var previewSubmitterCount: Int = 0
    @State private var isLoadingPreview = false
    
    private var isCurrentUserOwner: Bool {
        guard let current = AuthService.shared.session?.user.id.uuidString.lowercased(),
              let owner = scenarioWithStats.scenario.ownerId?.lowercased() else { return false }
        return current == owner
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Results")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                if let winnerId = scenarioWithStats.scenario.winnerSubmissionId, winnerId != nil {
                    Label("Winner picked", systemImage: "crown.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.yellow)
                } else {
                    Label("Awaiting winner", systemImage: "hourglass")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            
            Text(scenarioWithStats.scenario.description)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(2)
            
            // Winner preview row
            Group {
                if let song = previewSong {
                    HStack(spacing: 12) {
                        StackedAlbumArtworkMini(song: song, submitterCount: previewSubmitterCount, size: 44, isWinner: true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(song.title)
                                .appTextStyle(.secondary)
                                .fontWeight(.semibold)
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Text(song.artist)
                                .appTextStyle(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "arrow.right")
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 56)
                    .background(
                        RoundedRectangle(cornerRadius: 10).fill(Color(.tertiarySystemBackground))
                    )
                } else {
                    // Fallback skeleton if not loaded
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(.tertiarySystemBackground))
                        .frame(height: 56)
                        .overlay(
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.25)).frame(width: 44, height: 44)
                                VStack(alignment: .leading, spacing: 4) {
                                    RoundedRectangle(cornerRadius: 4).fill(Color.gray.opacity(0.25)).frame(width: 140, height: 10)
                                    RoundedRectangle(cornerRadius: 4).fill(Color.gray.opacity(0.2)).frame(width: 90, height: 9)
                                }
                                Spacer()
                                Image(systemName: "arrow.right")
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 12)
                        )
                }
            }
            
            HStack(spacing: 12) {
                Button(action: { onViewResults?() }) {
                    HStack(spacing: 6) {
                        Image(systemName: "music.note.list")
                        Text("Open Results")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12).fill(Color(.tertiarySystemBackground))
                    )
                }
                .buttonStyle(PlainButtonStyle())
                
                if scenarioWithStats.scenario.type == .user,
                   scenarioWithStats.scenario.winnerSubmissionId == nil,
                   isCurrentUserOwner {
                    Button(action: { onPickWinner?() }) {
                        HStack(spacing: 6) {
                            Image(systemName: "crown")
                            Text("Pick Winner")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12).fill(AppColors.accent)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.secondary.opacity(0.15), lineWidth: 0.5)
        )
        // Remove tap override so parent card receives taps for opening detail
        .onTapGesture { print("[Scenarios][EndedScenarioPlaylistCard] inner tap (ignored)") }
        .onAppear(perform: loadWinnerPreviewIfNeeded)
    }
    
    private func loadWinnerPreviewIfNeeded() {
        guard !isLoadingPreview, previewSong == nil,
              let winnerId = scenarioWithStats.scenario.winnerSubmissionId else { return }
        isLoadingPreview = true
        Task {
            defer { isLoadingPreview = false }
            do {
                let details = try await ScenarioService.shared.fetchScenarioDetails(scenarioId: scenarioWithStats.scenario.id)
                if let group = details.submissions.first(where: { g in g.submitters.contains(where: { $0.id == winnerId }) }) {
                    await MainActor.run {
                        self.previewSong = group.song
                        self.previewSubmitterCount = group.submitters.count
                    }
                }
            } catch {
                // Keep skeleton on failure
            }
        }
    }
}

private struct StackedAlbumArtworkMini: View {
    let song: Song
    let submitterCount: Int
    let size: CGFloat
    let isWinner: Bool
    
    var body: some View {
        ZStack {
            if submitterCount > 2 {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(Color(.tertiarySystemBackground))
                    .frame(width: size * 0.9, height: size * 0.9)
                    .offset(x: size * 0.08, y: size * 0.08)
            }
            if submitterCount > 1 {
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
                    .frame(width: size * 0.95, height: size * 0.95)
                    .offset(x: size * 0.04, y: size * 0.04)
            }
            ArtworkView(item: .song(song))
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                        .strokeBorder(isWinner ? Color.yellow.opacity(0.6) : Color.secondary.opacity(0.2), lineWidth: isWinner ? 1.5 : 1)
                )
        }
        .frame(width: size, height: size)
    }
}
*/
#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 

