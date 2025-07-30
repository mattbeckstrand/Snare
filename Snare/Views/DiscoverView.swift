import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct DiscoverView: View {
    @ObservedObject private var viewModel = DiscoverViewModel.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @AppStorage("hasShownNotificationPermissionRequest") private var hasShownNotificationPermissionRequest = false
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Search bar at top
                    searchBarSection
                        .background(Color(.systemBackground))
                        .zIndex(1)
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if viewModel.showingSearch {
                                searchSection
                            } else {
                                // Main content
                                mainContent
                                    .padding(.top, 20)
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
            
            // Check if we should show notification permission request
            checkNotificationPermissionRequest()
        }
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

            // Scope Picker removed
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
                                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: user.id) ?? UUID())) {
                    UserRowView(user: user)
                        .padding(.vertical, 4)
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
        VStack(spacing: 32) {
            // Tastemakers section
            tastemakersSection

            // Top Songs This Week section
            if !topSongsData.isEmpty {
                topSongsSection
            }

            // Popular Albums section
            if !viewModel.popularAlbums.isEmpty {
                popularAlbumsSection
            }

            // New Releases
            if !viewModel.newReleases.isEmpty {
                newReleasesSection
            }
        }
    }

    // MARK: - Top Songs Section

    @State private var showAllTopSongs = false
    // Compute top songs data with a fallback to popularSongs if mostListenedToday is empty
    private var topSongsData: [PopularSongDaily] {
        if !viewModel.mostListenedToday.isEmpty {
            print("🎧 [DiscoverView] Using mostListenedToday with count: \(viewModel.mostListenedToday.count)")
            return viewModel.mostListenedToday
        }
        // Map PopularSong -> PopularSongDaily so we can reuse the same row view
        let fallback = viewModel.popularSongs.map { popular in
            PopularSongDaily(song: popular.song, friendsWhoListened: popular.friendsWhoListened, metricCount: popular.listenCount)
        }
        print("🎧 [DiscoverView] Fallback to popularSongs with count: \(fallback.count)")
        return fallback
    }

    private var topSongsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeaderView(title: "Top Songs This Week", onSeeAll: {
                showAllTopSongs = true
            })

            VStack(spacing: 8) {
                ForEach(Array(topSongsData.prefix(5).enumerated()), id: \.element.song.id) { index, item in
                    NavigationLink(destination: NewSongDetailView(song: item.song)) {
                        TopSongRowView(song: item.song, listenCount: item.metricCount, rank: index + 1)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 20)

            .sheet(isPresented: $showAllTopSongs) {
                TopSongsFullListView(songs: topSongsData)
                    .environmentObject(authViewModel)
            }
        }
    }

    // MARK: - New Releases Section

    private var newReleasesSection: some View {
        NewReleasesSection(albums: viewModel.newReleases) {
            showAllNewReleases = true
        }
        .sheet(isPresented: $showAllNewReleases) {
            NewReleaseGridView(releases: viewModel.newReleases.map { NewRelease(album: $0, source: .appleMusic, releaseDate: Date()) })
        }
    }

    @State private var showAllNewReleases = false

    // MARK: - Popular Albums Section

    @State private var showAllPopularAlbums = false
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
            PopularAlbumsGridView(albums: viewModel.popularAlbums)
        }
    }

    // MARK: - Tastemakers Section

    private var tastemakersSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeaderView(title: "Tastemakers", onSeeAll: {
                // See all action
            })
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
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
            }
        }
    }
}

// MARK: - Supporting Views

struct GenreStoryCard: View {
    let genre: String
    let isSelected: Bool
    let action: () -> Void
    
    private var gradientColors: [Color] {
        switch genre {
        case "Pop": return [.pink.opacity(0.8), .purple.opacity(0.8)]
        case "Rock": return [.red.opacity(0.8), .orange.opacity(0.8)]
        case "Hip-Hop": return [.purple.opacity(0.8), .blue.opacity(0.8)]
        case "Electronic": return [.cyan.opacity(0.8), .blue.opacity(0.8)]
        case "R&B": return [.brown.opacity(0.8), .orange.opacity(0.8)]
        case "Country": return [.green.opacity(0.8), .yellow.opacity(0.8)]
        case "Jazz": return [.indigo.opacity(0.8), .purple.opacity(0.8)]
        case "Classical": return [.gray.opacity(0.8), .blue.opacity(0.8)]
        case "Indie": return [.mint.opacity(0.8), .teal.opacity(0.8)]
        case "Metal": return [.gray.opacity(0.8), .black.opacity(0.8)]
        default: return [.black.opacity(0.8), .gray.opacity(0.8)]
        }
    }
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 60, height: 60)
                    .overlay(
                        Circle()
                            .stroke(isSelected ? Color.black : Color.clear, lineWidth: 3)
                    )
                    .scaleEffect(isSelected ? 1.1 : 1.0)
                    .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                
                Text(genre)
                    .appTextStyle(.caption)
                    .foregroundColor(isSelected ? .black : .gray)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
    }
}


// ScrollOffsetPreferenceKey is defined in HomeView.swift and shared across views

// MARK: - Profile Image Preloading

extension DiscoverView {
    private func preloadDiscoverProfileImages() async {
        // Preload profile images for tastemakers
        let tastemakerUrls = viewModel.tastemakers.compactMap { $0.profile.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in tastemakerUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        // Preload profile images for search results if available
        let searchResultUrls = viewModel.userSearchResults.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
        for avatarUrl in searchResultUrls {
            ImageCacheService.shared.immediatePreloadProfileImage(urlString: avatarUrl)
        }
        
        print("🔍 [DiscoverView] Preloaded \(tastemakerUrls.count + searchResultUrls.count) profile images")
    }
}

// MARK: - Notification Permission Request Logic

extension DiscoverView {
    private func checkNotificationPermissionRequest() {
        // Only show if we haven't shown it before and user is authenticated
        guard !hasShownNotificationPermissionRequest && authViewModel.isAuthenticated else {
            return
        }
        
        // Check current notification status and request if needed
        Task {
            let settings = await PushNotificationService.shared.notificationCenter.notificationSettings()
            
            // Show request if not authorized or only provisional
            if settings.authorizationStatus == .notDetermined || settings.authorizationStatus == .provisional {
                await MainActor.run {
                    hasShownNotificationPermissionRequest = true
                }
                
                // Trigger the standard iOS permission request
                let granted = await PushNotificationService.shared.requestFullAuthorization()
                print("🔔 [DiscoverView] Permission request result: \(granted)")
            }
        }
    }
}

#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 

