import SwiftUI

// MARK: - Reviews Feed Configuration

enum ReviewsFeedFilter {
    case all
    case songs
    case albums
    case artists
    case user(String)
    case search(String)
    case following
}

enum ReviewsFeedSortOption {
    case newest
    case oldest
    case highestRated
    case lowestRated
    case mostCommented
    case alphabetical
}

enum ReviewsFeedDisplayMode {
    case list
    case grid
    case cards
    case reel
}

// MARK: - Main Reviews Feed Component

struct ReviewsFeedView: View {
    let filter: ReviewsFeedFilter
    let displayMode: ReviewsFeedDisplayMode
    let sortOption: ReviewsFeedSortOption
    
    // Optional configurations
    let showSearchBar: Bool
    let showFilterOptions: Bool
    let showSortOptions: Bool
    let enablePullToRefresh: Bool
    let enableInfiniteScroll: Bool
    let startingItem: Any?
    let onItemSelected: ((UserFavorite, Profile) -> Void)?
    let onUserTapped: ((Profile) -> Void)?
    
    // Internal state
    @StateObject private var reviewService = ReviewService.shared
    @StateObject private var profileViewModel = ProfileViewModel.shared
    @State private var reviews: [UserFavorite] = []
    @State private var reviewProfiles: [String: Profile] = [:]
    @State private var isLoading = false
    @State private var isRefreshing = false
    @State private var hasMoreData = true
    @State private var searchText = ""
    @State private var selectedSort = ReviewsFeedSortOption.newest
    @State private var selectedFilter = ReviewsFeedFilter.all
    @State private var currentPage = 0
    @State private var scrollPosition: Int = 0
    @State private var showFilterSheet = false
    @State private var errorMessage: String?
    @State private var showErrorAlert = false
    
    // Grid configuration
    private let gridColumns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]
    
    // MARK: - Initializers
    
    init(
        filter: ReviewsFeedFilter = .all,
        displayMode: ReviewsFeedDisplayMode = .list,
        sortOption: ReviewsFeedSortOption = .newest,
        showSearchBar: Bool = true,
        showFilterOptions: Bool = true,
        showSortOptions: Bool = true,
        enablePullToRefresh: Bool = true,
        enableInfiniteScroll: Bool = true,
        startingItem: Any? = nil,
        onItemSelected: ((UserFavorite, Profile) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) {
        self.filter = filter
        self.displayMode = displayMode
        self.sortOption = sortOption
        self.showSearchBar = showSearchBar
        self.showFilterOptions = showFilterOptions
        self.showSortOptions = showSortOptions
        self.enablePullToRefresh = enablePullToRefresh
        self.enableInfiniteScroll = enableInfiniteScroll
        self.startingItem = startingItem
        self.onItemSelected = onItemSelected
        self.onUserTapped = onUserTapped
    }
    
    // MARK: - Body
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search and filter header
                if showSearchBar || showFilterOptions {
                    headerView
                }
                
                // Content
                contentView
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if showSortOptions {
                        sortMenu
                    }
                }
            }
        }
        .onAppear {
            setupInitialState()
        }
        .sheet(isPresented: $showFilterSheet) {
            filterSheet
        }
        .alert("Error", isPresented: $showErrorAlert) {
            Button("OK") { }
        } message: {
            Text(errorMessage ?? "An error occurred")
        }
    }
    
    // MARK: - Header View
    
    @ViewBuilder
    private var headerView: some View {
        VStack(spacing: 16) {
            // Search bar
            if showSearchBar {
                searchBarView
            }
            
            // Filter options
            if showFilterOptions {
                filterOptionsView
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color(.systemBackground))
        .overlay(
            Rectangle()
                .frame(height: 0.5)
                .foregroundColor(Color(.systemGray4)),
            alignment: .bottom
        )
    }
    
    private var searchBarView: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            
            TextField("Search reviews...", text: $searchText)
                .textFieldStyle(PlainTextFieldStyle())
                .onSubmit {
                    performSearch()
                }
                .onChange(of: searchText) { _ in
                    if searchText.isEmpty {
                        selectedFilter = filter
                        loadReviews()
                    }
                }
            
            if !searchText.isEmpty {
                Button("Cancel") {
                    searchText = ""
                    selectedFilter = filter
                    loadReviews()
                }
                .foregroundColor(.blue)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.systemGray6))
        .cornerRadius(10)
    }
    
    private var filterOptionsView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(availableFilters, id: \.self) { filterOption in
                    FilterChip(
                        title: filterTitle(for: filterOption),
                        isSelected: isFilterSelected(filterOption),
                        action: {
                            selectedFilter = filterOption
                            loadReviews()
                        }
                    )
                }
                
                Button(action: { showFilterSheet = true }) {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                        Text("More")
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(20)
                }
            }
            .padding(.horizontal, 20)
        }
    }
    
    // MARK: - Content View
    
    @ViewBuilder
    private var contentView: some View {
        if isLoading && reviews.isEmpty {
            loadingView
        } else if reviews.isEmpty {
            emptyStateView
        } else {
            switch displayMode {
            case .list:
                listView
            case .grid:
                gridView
            case .cards:
                cardsView
            case .reel:
                reelView
            }
        }
    }
    
    private var listView: some View {
        List {
            ForEach(Array(filteredAndSortedReviews.enumerated()), id: \.element.id) { index, review in
                if let profile = reviewProfiles[review.userId] {
                    ReviewCard(
                        contentType: .userFavorite(review, profile),
                        style: .feed,
                        interactionMode: .interactive,
                        onUserTapped: {
                            onUserTapped?(profile)
                        },
                        onCardTapped: {
                            onItemSelected?(review, profile)
                        }
                    )
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                    .onAppear {
                        if enableInfiniteScroll && index == reviews.count - 3 {
                            loadMoreReviews()
                        }
                    }
                } else {
                    // Placeholder while profile loads
                    ReviewCard(
                        contentType: .userFavorite(review, placeholderProfile),
                        style: .feed,
                        interactionMode: .readOnly,
                        showUser: false
                    )
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                    .redacted(reason: .placeholder)
                }
            }
            
            if isLoading && !reviews.isEmpty {
                HStack {
                    Spacer()
                    ProgressView()
                        .padding()
                    Spacer()
                }
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(PlainListStyle())
        .refreshable {
            if enablePullToRefresh {
                await refreshReviews()
            }
        }
    }
    
    private var gridView: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: 16) {
                ForEach(Array(filteredAndSortedReviews.enumerated()), id: \.element.id) { index, review in
                    if let profile = reviewProfiles[review.userId] {
                        ReviewCard(
                            contentType: .userFavorite(review, profile),
                            style: .compact,
                            interactionMode: .interactive,
                            maxReviewLines: 2,
                            onUserTapped: {
                                onUserTapped?(profile)
                            },
                            onCardTapped: {
                                onItemSelected?(review, profile)
                            }
                        )
                        .onAppear {
                            if enableInfiniteScroll && index == reviews.count - 3 {
                                loadMoreReviews()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            
            if isLoading && !reviews.isEmpty {
                ProgressView()
                    .padding()
            }
        }
        .refreshable {
            if enablePullToRefresh {
                await refreshReviews()
            }
        }
    }
    
    private var cardsView: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(Array(filteredAndSortedReviews.enumerated()), id: \.element.id) { index, review in
                    if let profile = reviewProfiles[review.userId] {
                        ReviewCard(
                            contentType: .userFavorite(review, profile),
                            style: .profile,
                            interactionMode: .interactive,
                            onUserTapped: {
                                onUserTapped?(profile)
                            },
                            onCardTapped: {
                                onItemSelected?(review, profile)
                            }
                        )
                        .onAppear {
                            if enableInfiniteScroll && index == reviews.count - 3 {
                                loadMoreReviews()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            
            if isLoading && !reviews.isEmpty {
                ProgressView()
                    .padding()
            }
        }
        .refreshable {
            if enablePullToRefresh {
                await refreshReviews()
            }
        }
    }
    
    private var reelView: some View {
        GeometryReader { geometry in
            TabView(selection: $scrollPosition) {
                ForEach(Array(filteredAndSortedReviews.enumerated()), id: \.element.id) { index, review in
                    if let profile = reviewProfiles[review.userId] {
                        ZStack {
                            Color.black.ignoresSafeArea()
                            
                            ReviewCard(
                                contentType: .userFavorite(review, profile),
                                style: .reel,
                                interactionMode: .interactive,
                                onUserTapped: {
                                    onUserTapped?(profile)
                                },
                                onCardTapped: {
                                    onItemSelected?(review, profile)
                                }
                            )
                        }
                        .tag(index)
                        .onAppear {
                            if enableInfiniteScroll && index == reviews.count - 3 {
                                loadMoreReviews()
                            }
                        }
                    }
                }
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            .ignoresSafeArea()
        }
        .onAppear {
            setupReelPosition()
        }
    }
    
    // MARK: - Supporting Views
    
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
            
            Text("Loading reviews...")
                .font(.headline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Image(systemName: emptyStateIcon)
                .font(.system(size: 60))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text(emptyStateTitle)
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Text(emptyStateMessage)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
            if case .search = selectedFilter {
                Button("Clear Search") {
                    searchText = ""
                    selectedFilter = filter
                    loadReviews()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var sortMenu: some View {
        Menu {
            ForEach([ReviewsFeedSortOption.newest, .oldest, .highestRated, .lowestRated, .mostCommented, .alphabetical], id: \.self) { option in
                Button(action: {
                    selectedSort = option
                    loadReviews()
                }) {
                    HStack {
                        Text(sortTitle(for: option))
                        if selectedSort == option {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 16, weight: .medium))
        }
    }
    
    private var filterSheet: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Content Type")
                        .font(.headline)
                    
                    VStack(spacing: 12) {
                        FilterRow(title: "All Reviews", isSelected: selectedFilter == .all) {
                            selectedFilter = .all
                        }
                        FilterRow(title: "Songs", isSelected: selectedFilter == .songs) {
                            selectedFilter = .songs
                        }
                        FilterRow(title: "Albums", isSelected: selectedFilter == .albums) {
                            selectedFilter = .albums
                        }
                        FilterRow(title: "Artists", isSelected: selectedFilter == .artists) {
                            selectedFilter = .artists
                        }
                    }
                }
                
                VStack(alignment: .leading, spacing: 16) {
                    Text("Sort By")
                        .font(.headline)
                    
                    VStack(spacing: 12) {
                        ForEach([ReviewsFeedSortOption.newest, .oldest, .highestRated, .lowestRated, .mostCommented], id: \.self) { option in
                            FilterRow(title: sortTitle(for: option), isSelected: selectedSort == option) {
                                selectedSort = option
                            }
                        }
                    }
                }
                
                Spacer()
            }
            .padding(20)
            .navigationTitle("Filter & Sort")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        showFilterSheet = false
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Apply") {
                        showFilterSheet = false
                        loadReviews()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
    
    // MARK: - Computed Properties
    
    private var navigationTitle: String {
        switch filter {
        case .all:
            return "Reviews"
        case .songs:
            return "Song Reviews"
        case .albums:
            return "Album Reviews"
        case .artists:
            return "Artist Reviews"
        case .user(let username):
            return "\(username)'s Reviews"
        case .search:
            return "Search Results"
        case .following:
            return "Following Reviews"
        }
    }
    
    private var availableFilters: [ReviewsFeedFilter] {
        [.all, .songs, .albums, .artists]
    }
    
    private var filteredAndSortedReviews: [UserFavorite] {
        var filtered = reviews
        
        // Apply filter
        switch selectedFilter {
        case .all:
            break
        case .songs:
            filtered = filtered.filter { $0.itemType == "song" }
        case .albums:
            filtered = filtered.filter { $0.itemType == "album" }
        case .artists:
            filtered = filtered.filter { $0.itemType == "artist" }
        case .user(let userId):
            filtered = filtered.filter { $0.userId == userId }
        case .search(let query):
            let lowercaseQuery = query.lowercased()
            filtered = filtered.filter { review in
                (review.title?.lowercased().contains(lowercaseQuery) == true) ||
                (review.artist?.lowercased().contains(lowercaseQuery) == true) ||
                (review.review?.lowercased().contains(lowercaseQuery) == true)
            }
        case .following:
            // Filter to only following users (would need following list)
            break
        }
        
        // Apply sort
        switch selectedSort {
        case .newest:
            filtered = filtered.sorted { $0.createdAt > $1.createdAt }
        case .oldest:
            filtered = filtered.sorted { $0.createdAt < $1.createdAt }
        case .highestRated:
            filtered = filtered.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) }
        case .lowestRated:
            filtered = filtered.sorted { ($0.rating ?? 0) < ($1.rating ?? 0) }
        case .mostCommented:
            // Would need comment count in the model
            break
        case .alphabetical:
            filtered = filtered.sorted { ($0.title ?? "") < ($1.title ?? "") }
        }
        
        return filtered
    }
    
    private var emptyStateIcon: String {
        switch selectedFilter {
        case .all:
            return "star.bubble"
        case .songs:
            return "music.note"
        case .albums:
            return "square.stack"
        case .artists:
            return "person.wave.2"
        case .user:
            return "person.circle"
        case .search:
            return "magnifyingglass"
        case .following:
            return "person.2"
        }
    }
    
    private var emptyStateTitle: String {
        switch selectedFilter {
        case .all:
            return "No Reviews Yet"
        case .songs:
            return "No Song Reviews"
        case .albums:
            return "No Album Reviews"
        case .artists:
            return "No Artist Reviews"
        case .user:
            return "No Reviews from User"
        case .search:
            return "No Results Found"
        case .following:
            return "No Reviews from Following"
        }
    }
    
    private var emptyStateMessage: String {
        switch selectedFilter {
        case .all:
            return "Start reviewing your favorite music to see reviews here."
        case .songs:
            return "No song reviews have been shared yet."
        case .albums:
            return "No album reviews have been shared yet."
        case .artists:
            return "No artist reviews have been shared yet."
        case .user:
            return "This user hasn't shared any reviews yet."
        case .search:
            return "Try adjusting your search terms or browse all reviews."
        case .following:
            return "Follow more users to see their reviews here."
        }
    }
    
    private var placeholderProfile: Profile {
        Profile(
            id: "placeholder",
            username: "Loading...",
            display_name: "Loading...",
            avatar_url: nil,
            bio: nil,
            created_at: nil,
            theme_preference: nil,
            notification_settings: nil,
            privacy_settings: nil,
            website_links: nil,
            name: nil,
            provider: nil,
            password: nil
        )
    }
    
    // MARK: - Helper Methods
    
    private func setupInitialState() {
        selectedFilter = filter
        selectedSort = sortOption
        loadReviews()
    }
    
    private func setupReelPosition() {
        if let startingItem = startingItem {
            // Find the starting position based on the starting item
            if let startingIndex = reviews.firstIndex(where: { review in
                if let song = startingItem as? Song {
                    return review.itemType == "song" && review.itemId == song.id.uuidString
                } else if let album = startingItem as? Album {
                    return review.itemType == "album" && review.itemId == album.id.uuidString
                } else if let artist = startingItem as? String {
                    return review.itemType == "artist" && review.itemId == artist
                }
                return false
            }) {
                scrollPosition = startingIndex
            }
        }
    }
    
    private func loadReviews() {
        isLoading = true
        currentPage = 0
        hasMoreData = true
        
        Task {
            do {
                let newReviews = try await fetchReviews(page: 0)
                await MainActor.run {
                    reviews = newReviews
                    loadProfilesForReviews(newReviews)
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                    isLoading = false
                }
            }
        }
    }
    
    private func loadMoreReviews() {
        guard !isLoading && hasMoreData else { return }
        
        isLoading = true
        let nextPage = currentPage + 1
        
        Task {
            do {
                let newReviews = try await fetchReviews(page: nextPage)
                await MainActor.run {
                    if newReviews.isEmpty {
                        hasMoreData = false
                    } else {
                        reviews.append(contentsOf: newReviews)
                        loadProfilesForReviews(newReviews)
                        currentPage = nextPage
                    }
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                    isLoading = false
                }
            }
        }
    }
    
    private func refreshReviews() async {
        isRefreshing = true
        
        do {
            let newReviews = try await fetchReviews(page: 0)
            await MainActor.run {
                reviews = newReviews
                loadProfilesForReviews(newReviews)
                currentPage = 0
                hasMoreData = true
                isRefreshing = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                showErrorAlert = true
                isRefreshing = false
            }
        }
    }
    
    private func fetchReviews(page: Int) async throws -> [UserFavorite] {
        let limit = 20
        let offset = page * limit
        
        switch selectedFilter {
        case .all, .search:
            return try await reviewService.fetchAllReviews(limit: limit, offset: offset)
        case .songs:
            return try await reviewService.fetchSongReviews(limit: limit, offset: offset)
        case .albums:
            return try await reviewService.fetchAlbumReviews(limit: limit, offset: offset)
        case .artists:
            return try await reviewService.fetchArtistReviews(limit: limit, offset: offset)
        case .user(let userId):
            return try await reviewService.fetchUserReviews(userId: userId, limit: limit, offset: offset)
        case .following:
            return try await reviewService.fetchFollowingReviews(limit: limit, offset: offset)
        }
    }
    
    private func loadProfilesForReviews(_ reviews: [UserFavorite]) {
        let userIds = Array(Set(reviews.map { $0.userId }))
        
        Task {
            for userId in userIds {
                if reviewProfiles[userId] == nil {
                    do {
                        let profile = try await profileViewModel.getProfile(userId: userId)
                        await MainActor.run {
                            reviewProfiles[userId] = profile
                        }
                    } catch {
                        // Handle profile loading error silently
                        continue
                    }
                }
            }
        }
    }
    
    private func performSearch() {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        selectedFilter = .search(searchText)
        loadReviews()
    }
    
    private func filterTitle(for filter: ReviewsFeedFilter) -> String {
        switch filter {
        case .all:
            return "All"
        case .songs:
            return "Songs"
        case .albums:
            return "Albums"
        case .artists:
            return "Artists"
        case .user:
            return "User"
        case .search:
            return "Search"
        case .following:
            return "Following"
        }
    }
    
    private func sortTitle(for sort: ReviewsFeedSortOption) -> String {
        switch sort {
        case .newest:
            return "Newest"
        case .oldest:
            return "Oldest"
        case .highestRated:
            return "Highest Rated"
        case .lowestRated:
            return "Lowest Rated"
        case .mostCommented:
            return "Most Commented"
        case .alphabetical:
            return "A-Z"
        }
    }
    
    private func isFilterSelected(_ filter: ReviewsFeedFilter) -> Bool {
        switch (selectedFilter, filter) {
        case (.all, .all), (.songs, .songs), (.albums, .albums), (.artists, .artists):
            return true
        case (.user(let id1), .user(let id2)):
            return id1 == id2
        case (.search(let query1), .search(let query2)):
            return query1 == query2
        case (.following, .following):
            return true
        default:
            return false
        }
    }
}

// MARK: - Supporting Components

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(isSelected ? .white : .primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isSelected ? Color.blue : Color(.systemGray6))
                .cornerRadius(20)
        }
    }
}

struct FilterRow: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                
                Spacer()
                
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.blue)
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Extensions for ReviewService

extension ReviewService {
    func fetchAllReviews(limit: Int, offset: Int) async throws -> [UserFavorite] {
        // Implementation would depend on your existing ReviewService
        // This is a placeholder that would need to be implemented
        return []
    }
    
    func fetchSongReviews(limit: Int, offset: Int) async throws -> [UserFavorite] {
        // Implementation would filter by item_type = 'song'
        return []
    }
    
    func fetchAlbumReviews(limit: Int, offset: Int) async throws -> [UserFavorite] {
        // Implementation would filter by item_type = 'album'
        return []
    }
    
    func fetchArtistReviews(limit: Int, offset: Int) async throws -> [UserFavorite] {
        // Implementation would filter by item_type = 'artist'
        return []
    }
    
    func fetchUserReviews(userId: String, limit: Int, offset: Int) async throws -> [UserFavorite] {
        // Implementation would filter by user_id
        return []
    }
    
    func fetchFollowingReviews(limit: Int, offset: Int) async throws -> [UserFavorite] {
        // Implementation would join with following relationships
        return []
    }
}

// MARK: - Preview

struct ReviewsFeedView_Previews: PreviewProvider {
    static var previews: some View {
        ReviewsFeedView(
            filter: .all,
            displayMode: .list,
            sortOption: .newest
        )
    }
}