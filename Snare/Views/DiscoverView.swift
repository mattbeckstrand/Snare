import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct DiscoverView: View {
    @ObservedObject private var viewModel = DiscoverViewModel.shared
    @ObservedObject private var scenarioService = ScenarioService.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showAllTastemakers = false
    @State private var showAllNewReleases = false
    @State private var showAllPopularAlbums = false
    @State private var showAllTopSongs = false
    @State private var showAllScenarios = false
    @State private var showComposeScenario = false
    @State private var selectedProfileForNavigation: UUID? = nil
    @State private var selectedScenarioForResults: Scenario? = nil
    @State private var scenarioPage: Int = 0
    // Scenarios-only feed state
    @State private var scenariosFeed: [ScenarioWithStats] = []
    @State private var isLoadingScenariosFeed: Bool = true
    @State private var scenariosFeedError: String? = nil



    
    var body: some View {
        NavigationView {
            ZStack {
                AppColors.background.ignoresSafeArea(edges: .top)
                
                VStack(spacing: 0) {
                    // Search bar at top
                    searchBarSection
                        .background(AppColors.background)
                        .zIndex(1)
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if viewModel.showingSearch {
                                searchSection
                            } else {
                                // Main content
                                mainContent
                                    .padding(.top, 24)
                            }
                        }
                    }
                    .background(Color.clear) // Prevent gray overlay during refresh
                    .refreshable {
                        // Pull-to-refresh should always fetch the latest data
                        await viewModel.refreshContent(force: true)
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $selectedScenarioForResults) { scenario in
            ScenarioResultsView(scenario: scenario)
        }
        .sheet(isPresented: $showAllScenarios) {
            AllScenariosView()
        }
        .fullScreenCover(item: $selectedProfileForNavigation) { profileId in
            UserProfileView(userID: profileId, showCustomNavBar: true)
                .environmentObject(authViewModel)
        }
        // Top Songs sheet removed from Discover for now
        .onAppear {
            // SEAMLESS PROFILE LOADING: Preload profile images for discover page
            Task {
                // Preload profile images for search results and popular users
                await preloadDiscoverProfileImages()
            }
            
            // Always perform a quick refresh when the Discover tab becomes visible
            Task.detached(priority: .background) {
                await viewModel.refreshContent(force: true)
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

    }
    
    private var searchBarSection: some View {
        VStack(spacing: 16) {
            // Search bar
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .appTextStyle(.body)
                    .foregroundColor(.gray)
                
                TextField("Search songs, albums, artists, people...", text: $viewModel.searchText)
                    .appTextStyle(.body)
                    .onChange(of: viewModel.searchText) { newValue in
                        viewModel.showingSearch = !newValue.isEmpty
                        if !newValue.isEmpty {
                            viewModel.search(query: newValue)
                        }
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
            .padding(.horizontal, 20)
            .padding(.top, 10)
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
        VStack(spacing: 20) {
            scenariosOnlyFeed
            Color.clear.frame(height: 20)
        }
    }



    // MARK: - New Releases Section

    private var newReleasesSection: some View {
        NewReleasesSection(albums: viewModel.newReleases) {
            showAllNewReleases = true
        }
        .sheet(isPresented: $showAllNewReleases) {
            NewReleasesSheet(preloadedAlbums: viewModel.newReleases)
        }
    }

    // MARK: - Popular Albums Section

    private var popularAlbumsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeaderView(title: "Popular Albums", onSeeAll: {
                showAllPopularAlbums = true
            })

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8)
                ], spacing: 12) {
                    ForEach(Array(viewModel.popularAlbums.prefix(6))) { popularAlbum in
                        NavigationLink(destination: AlbumDetailView(album: popularAlbum.album)) {
                            AlbumCoverCard(album: popularAlbum.album)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(height: 200)
        }
        .sheet(isPresented: $showAllPopularAlbums) {
            PopularAlbumsSheet(preloadedAlbums: viewModel.popularAlbums)
        }
    }



    // MARK: - Enhanced SongDrop Hero Section
    private var enhancedSongDropHeroSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SongDrops")
                        .appTextStyle(.sectionTitle)
                        .foregroundColor(.primary)
                    Text("Match songs to scenarios, build community playlists")
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Button("New Post") {
                    showComposeScenario = true
                }
                .appTextStyle(.secondary)
                .foregroundColor(AppColors.accent)
                
                Button("See all") {
                    showAllScenarios = true
                }
                .appTextStyle(.secondary)
                .foregroundColor(AppColors.accent)
            }
            .padding(.horizontal, 20)

            if scenarioService.scenarioTimeline.isEmpty {
                ScenarioCardSkeleton()
                    .padding(.horizontal, 20)
                    .onAppear {
                        Task { _ = try? await scenarioService.fetchScenarioTimeline(limit: 3, windowDays: 3) }
                    }
            } else {
                TabView(selection: $scenarioPage) {
                    ForEach(Array(scenarioService.scenarioTimeline.prefix(3)).indices, id: \.self) { idx in
                        ScenarioCard(
                            scenarioWithStats: scenarioService.scenarioTimeline[idx],
                            onViewResults: { scenario in
                                selectedScenarioForResults = scenario
                            }
                        )
                        .frame(width: UIScreen.main.bounds.width - 60) // narrow cards to show peek
                        .clipped()
                        .tag(idx)
                    }
                }
                .frame(height: 300)
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            }
        }
        .onAppear {
            Task { _ = try? await scenarioService.fetchScenarioTimeline(limit: 3, windowDays: 3) }
        }
        .sheet(isPresented: $showComposeScenario) {
            ScenarioComposeSheet()
        }
    }

    // Tastemakers section removed for now

    // MARK: - Enhanced Popular Albums Section
    private var enhancedPopularAlbumsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            EnhancedSectionHeader(
                title: "Popular Albums",
                subtitle: "Trending this week",
                onSeeAll: { showAllPopularAlbums = true }
            )

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8)
                ], spacing: 12) {
                    ForEach(Array(viewModel.popularAlbums.prefix(6))) { popularAlbum in
                        NavigationLink(destination: AlbumDetailView(album: popularAlbum.album)) {
                            EnhancedAlbumCard(album: popularAlbum.album, badge: "Popular")
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(height: 200)
        }
        .sheet(isPresented: $showAllPopularAlbums) {
            PopularAlbumsSheet(preloadedAlbums: viewModel.popularAlbums)
        }
    }

    // MARK: - Enhanced New Releases Section (3-across)
    private var enhancedNewReleasesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            EnhancedSectionHeader(
                title: "New Releases",
                subtitle: "Fresh music",
                onSeeAll: { showAllNewReleases = true }
            )

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 20) {
                ForEach(viewModel.newReleases.prefix(12)) { album in
                    NavigationLink(destination: AlbumDetailView(album: album)) {
                        EnhancedAlbumCard(album: album)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 20)
        }
        .sheet(isPresented: $showAllNewReleases) {
            NewReleasesSheet(preloadedAlbums: viewModel.newReleases)
        }
    }

    // Top Songs section removed for now

    // MARK: - Tastemakers Section

    private var tastemakersSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeaderView(title: "Tastemakers", onSeeAll: {
                showAllTastemakers = true
            })
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(Array(viewModel.tastemakers.prefix(4))) { tastemaker in
                        if let userId = UUID(uuidString: tastemaker.profile.id),
                           let relationshipStatus = viewModel.tastemakerRelationshipStatuses[userId] {
                            TastemakerCardView(tastemaker: tastemaker, relationshipStatus: relationshipStatus)
                        } else {
                            TastemakerCardView(tastemaker: tastemaker)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            .sheet(isPresented: $showAllTastemakers) {
                NavigationView {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(viewModel.tastemakers) { tastemaker in
                                if let userId = UUID(uuidString: tastemaker.profile.id),
                                   let relationshipStatus = viewModel.tastemakerRelationshipStatuses[userId] {
                                    TastemakerCardView(tastemaker: tastemaker, relationshipStatus: relationshipStatus)
                                } else {
                                    TastemakerCardView(tastemaker: tastemaker)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                    .navigationTitle("Tastemakers")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") { showAllTastemakers = false }
                        }
                    }
                }
                .environmentObject(authViewModel)
            }
        }
    }



    // MARK: - Scenario Hero Section
    private var scenarioHeroSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Scenarios").font(.headline)
                Spacer()
                Button("See all") {}
                    .font(.subheadline)
            }
            .padding(.horizontal, 20)

            Group {
                if scenarioService.scenarioTimeline.isEmpty {
                    ScenarioCardSkeleton()
                        .onAppear {
                            Task { _ = try? await scenarioService.fetchScenarioTimeline(limit: 3, windowDays: 3) }
                        }
                } else {
                    VStack(spacing: 8) {
                        TabView(selection: $scenarioPage) {
                            ForEach(Array(scenarioService.scenarioTimeline.prefix(3)).indices, id: \.self) { idx in
                                ScenarioCard(
                                    scenarioWithStats: scenarioService.scenarioTimeline[idx],
                                    onViewResults: { scenario in
                                        selectedScenarioForResults = scenario
                                    }
                                )
                                .frame(width: UIScreen.main.bounds.width - 60) // narrow cards to show peek
                                .clipped()
                                .tag(idx)
                            }
                        }
                        .frame(height: 320)
                        .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))

                        // Page indicators
                        HStack(spacing: 6) {
                            let count = min(3, scenarioService.scenarioTimeline.count)
                            ForEach(0..<count, id: \.self) { i in
                                Circle()
                                    .fill(i == scenarioPage ? AppColors.accent : Color.secondary.opacity(0.4))
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .onAppear {
                        Task { _ = try? await scenarioService.fetchScenarioTimeline(limit: 3, windowDays: 3) }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - Scenarios-only feed
extension DiscoverView {
    private var scenariosOnlyFeed: some View {
        Group {
            if isLoadingScenariosFeed {
                VStack { ProgressView("Loading scenarios...").padding() }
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
                                // Present submission sheet via ScenarioCard internal sheet for consistency
                                // Use ScenarioDetailView to route actions uniformly
                                selectedScenarioForResults = nil
                                // Fallback: open ScenarioSubmissionSheet directly
                                // Presented by AllScenariosCard button
                            },
                            onVoteSongs: { scenario in
                                selectedScenarioForResults = nil
                                // Voting presented from AllScenariosCard button
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .task { if scenariosFeed.isEmpty { await loadScenariosFeed() } }
            }
        }
    }

    private func loadScenariosFeed() async {
        await MainActor.run {
            isLoadingScenariosFeed = true
            scenariosFeedError = nil
        }
        do {
            let scenarios = try await scenarioService.fetchScenarioTimeline(limit: 30, windowDays: 30)
            await MainActor.run {
                self.scenariosFeed = scenarios
                self.isLoadingScenariosFeed = false
            }
        } catch {
            await MainActor.run {
                self.scenariosFeedError = "Failed to load scenarios: \(error.localizedDescription)"
                self.isLoadingScenariosFeed = false
            }
        }
    }
}

// MARK: - Supporting Views

struct EnhancedSectionHeader: View {
    let title: String
    let subtitle: String
    let onSeeAll: (() -> Void)?
    let buttonText: String
    
    init(title: String, subtitle: String, onSeeAll: (() -> Void)? = nil, buttonText: String = "See all") {
        self.title = title
        self.subtitle = subtitle
        self.onSeeAll = onSeeAll
        self.buttonText = buttonText
    }
    
    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .appTextStyle(.sectionTitle)
                    .foregroundColor(.primary)
                Text(subtitle)
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            if let onSeeAll = onSeeAll {
                Button(buttonText) { onSeeAll() }
                    .appTextStyle(.secondary)
                    .foregroundColor(AppColors.accent)
            }
        }
        .padding(.horizontal, 20)
    }
}

struct EnhancedAlbumCard: View {
    let album: Album
    let badge: String?
    
    init(album: Album, badge: String? = nil) {
        self.album = album
        self.badge = badge
    }
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                ArtworkView(item: .album(name: album.title,
                                 artist: album.artist,
                                 url: album.artworkUrl))
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: CGFloat.infinity)
                    .aspectRatio(1, contentMode: .fill)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.secondary.opacity(0.1), lineWidth: 0.5)
                    )
                    .debugSize("EnhancedAlbumCard.artwork")
                
                // Badge overlay
                if let badge = badge {
                    Text(badge)
                        .appTextStyle(.footnote)
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(AppColors.accent)
                        )
                        .padding(8)
                }
            }

            VStack(spacing: 4) {
                Text(album.title)
                    .appTextStyle(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)

                Text(album.artist)
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

struct EnhancedTastemakerCard: View {
    let tastemaker: Tastemaker
    let relationshipStatus: RelationshipStatus?
    let onProfileTapped: (() -> Void)?

    init(
        tastemaker: Tastemaker,
        relationshipStatus: RelationshipStatus?,
        onProfileTapped: (() -> Void)? = nil
    ) {
        self.tastemaker = tastemaker
        self.relationshipStatus = relationshipStatus
        self.onProfileTapped = onProfileTapped
    }
    
    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                // Profile image with Kingfisher caching
                ProfileAvatar(
                    avatarUrl: tastemaker.profile.avatar_url,
                    size: 80,
                    borderWidth: 1,
                    borderColor: Color.secondary.opacity(0.2)
                )
                .onTapGesture {
                    onProfileTapped?()
                }
                
                // Activity indicator
                Circle()
                    .fill(AppColors.accent)
                    .frame(width: 16, height: 16)
                    .overlay(
                        Circle()
                            .strokeBorder(Color(.systemBackground), lineWidth: 2)
                    )
            }
            
            VStack(spacing: 4) {
                Text(tastemaker.profile.display_name ?? tastemaker.profile.username ?? "User")
                    .appTextStyle(.secondary)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text("Tastemaker")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: 100)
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

// MARK: - Top Songs Sheet
struct TopSongsSheet: View {
    let songs: [PopularSong]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(Array(songs.prefix(25).enumerated()), id: \.offset) { index, popularSong in
                        let song = popularSong.song
                        NavigationLink(destination: NewSongDetailView(song: song)) {
                            HStack(spacing: 12) {
                                // Rank number
                                ZStack {
                                    Circle()
                                        .fill(index < 3 ? AppColors.accent.opacity(0.15) : Color(.secondarySystemBackground))
                                        .frame(width: 32, height: 32)
                                    Text("\(index + 1)")
                                        .appTextStyle(.caption)
                                        .fontWeight(.bold)
                                        .foregroundColor(index < 3 ? AppColors.accent : .primary)
                                }
                                
                                // Song artwork
                                ArtworkView(item: .song(song))
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                
                                // Song info
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(song.title)
                                        .appTextStyle(.secondary)
                                        .fontWeight(.semibold)
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                    
                                    Text(song.artist)
                                        .appTextStyle(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                
                                Spacer()
                                
                                // Listen count
                                Text("\(popularSong.listenCount)")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                                    .fontWeight(.medium)
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.top, 16)
            }
            .navigationTitle("Top Songs")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - All Scenarios View
struct AllScenariosView: View {
    @ObservedObject private var scenarioService = ScenarioService.shared
    @Environment(\.dismiss) private var dismiss
    @State private var allScenarios: [ScenarioWithStats] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedScenarioForResults: Scenario?
    @State private var selectedScenarioForSubmission: Scenario?
    @State private var selectedScenarioForVoting: Scenario?
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.blue.ignoresSafeArea(edges: .top)
                
                if isLoading {
                    VStack {
                        ProgressView("Loading scenarios...")
                            .padding()
                    }
                } else if let errorMessage = errorMessage {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundColor(.orange)
                        Text("Error")
                            .font(.headline)
                        Text(errorMessage)
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Try Again") {
                            loadAllScenarios()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 20) {
                            ForEach(allScenarios, id: \.scenario.id) { scenarioWithStats in
                                AllScenariosCard(
                                    scenarioWithStats: scenarioWithStats,
                                    onViewResults: { scenario in
                                        selectedScenarioForResults = scenario
                                    },
                                    onSubmitSong: { scenario in
                                        selectedScenarioForSubmission = scenario
                                    },
                                    onVoteSongs: { scenario in
                                        selectedScenarioForVoting = scenario
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                }
            }
            .navigationTitle("SongDrops")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .sheet(item: $selectedScenarioForResults) { scenario in
            ScenarioResultsView(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForSubmission) { scenario in
            ScenarioSubmissionSheet(scenario: scenario)
        }
        .sheet(item: $selectedScenarioForVoting) { scenario in
            ScenarioVotingView(scenario: scenario)
        }
        .onAppear {
            loadAllScenarios()
        }
    }
    
    private func loadAllScenarios() {
        Task {
            isLoading = true
            errorMessage = nil
            
            do {
                // Fetch more scenarios with a larger limit and window
                let scenarios = try await scenarioService.fetchScenarioTimeline(limit: 20, windowDays: 30)
                await MainActor.run {
                    allScenarios = scenarios
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Failed to load scenarios: \(error.localizedDescription)"
                    isLoading = false
                }
            }
        }
    }
}

// MARK: - All Scenarios Card
struct AllScenariosCard: View {
    let scenarioWithStats: ScenarioWithStats
    let onViewResults: ((Scenario) -> Void)?
    let onSubmitSong: ((Scenario) -> Void)?
    let onVoteSongs: ((Scenario) -> Void)?
    
    private var statusText: String {
        if scenarioWithStats.isExpired {
            return "Completed"
        } else if scenarioWithStats.timeRemaining > 0 {
            return "Active"
        } else {
            return "Expired"
        }
    }
    
    private var statusColor: Color {
        if scenarioWithStats.isExpired {
            return .green
        } else if scenarioWithStats.timeRemaining > 0 {
            return .blue
        } else {
            return .orange
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with status
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(scenarioWithStats.scenario.title)
                        .appTextStyle(.secondary)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                    
                    Text(scenarioWithStats.scenario.description)
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                
                Spacer()
                
                // Status badge
                Text(statusText)
                    .appTextStyle(.footnote)
                    .fontWeight(.medium)
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(statusColor)
                    )
            }
            
            // Stats row
            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    Image(systemName: "music.note")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("\(scenarioWithStats.submissionCount) submissions")
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                }
                
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(scenarioWithStats.scenario.createdAt.formatted(date: .abbreviated, time: .omitted))
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            
            // Action button
            if scenarioWithStats.isExpired {
                Button("🏆 View Results") {
                    onViewResults?(scenarioWithStats.scenario)
                }
                .buttonStyle(ScenarioButtonStyle(color: AppColors.accent))
                .frame(maxWidth: .infinity)
            } else if scenarioWithStats.canSubmit {
                Button("Submit Song") {
                    onSubmitSong?(scenarioWithStats.scenario)
                }
                .buttonStyle(ScenarioButtonStyle(color: .blue))
                .frame(maxWidth: .infinity)
            } else if scenarioWithStats.canVote {
                Button("Vote & View Songs") {
                    onVoteSongs?(scenarioWithStats.scenario)
                }
                .buttonStyle(ScenarioButtonStyle(color: .blue))
                .frame(maxWidth: .infinity)
            } else {
                Button("View Songs") {
                    onVoteSongs?(scenarioWithStats.scenario)
                }
                .buttonStyle(ScenarioButtonStyle(color: .gray))
                .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
                .shadow(color: .black.opacity(0.06), radius: 4, x: 0, y: 2)
        )
    }
}

#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 

