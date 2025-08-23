import SwiftUI

struct ReviewYourMusicView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    @State private var showDiscoverySheet = false
    
    enum SearchFilter: String, CaseIterable {
        case songs = "Songs"
        case albums = "Albums"
        case artists = "Artists"
    }
    
    enum SearchResult: Identifiable {
        case song(Song)
        case artist(Artist)
        case album(Album)

        var id: String {
            switch self {
            case .song(let song):
                return "song-\(song.id.uuidString)"
            case .artist(let artist):
                return "artist-\(artist.id)"
            case .album(let album):
                return "album-\(album.id.uuidString)"
            }
        }
    }
    
    // Search functionality
    @State private var searchText = ""
    @State private var searchResults: [SearchResult] = []
    @State private var searchFilter: SearchFilter = .songs
    @State private var isSearching = false
    @State private var showSearchResults = false
    private let musicServiceManager = MusicServiceManager.shared
    
    private var isPlatformlessUser: Bool {
        !musicServiceManager.hasAnyConnection
    }
    
    var filteredResults: [SearchResult] {
        switch searchFilter {
        case .songs:
            return searchResults.filter { if case .song = $0 { return true }; return false }
        case .albums:
            return searchResults.filter { if case .album = $0 { return true }; return false }
        case .artists:
            return searchResults.filter { if case .artist = $0 { return true }; return false }
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()
                
                VStack(spacing: 0) {
                    ReviewYourMusicHeaderView(searchText: $searchText, searchFilter: $searchFilter, showSearchResults: $showSearchResults, searchResults: $searchResults, onPerformSearch: performSearch, onDismiss: { dismiss() })
                    
                    ReviewYourMusicContentView(
                        viewModel: viewModel,
                        isPlatformlessUser: isPlatformlessUser,
                        showSearchResults: showSearchResults,
                        isSearching: isSearching,
                        filteredResults: filteredResults,
                        selectedSong: $selectedSong,
                        showActionDialog: $showActionDialog
                    )
                }
            }
            .navigationBarHidden(true)
        }
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationView {
                NewSongDetailView(song: song)
                    .environmentObject(authViewModel)
            }
        }
        .sheet(isPresented: $showDiscoverySheet) {
            if let song = selectedSong {
                ShareDiscoverySheet(song: song) {
                    showDiscoverySheet = false
                }
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSong {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Refresh data after review is added
                        Task {
                            await viewModel.fetchListeningHistory()
                        }
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Share Recommendation") { 
                showDiscoverySheet = true 
            }
            Button("Cancel", role: .cancel) { }
        }
        .onChange(of: searchText) { _, newValue in
            if newValue.isEmpty {
                searchResults = []
                showSearchResults = false
            } else if newValue.count >= 2 {
                // Auto-search after 2 characters
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 second delay
                    if searchText == newValue { // Make sure search text hasn't changed
                        performSearch()
                    }
                }
            }
        }
        .onAppear {
            // Load user profile and listening history when view appears
            Task {
                // Ensure user profile is loaded first
                if viewModel.user == nil {
                    await viewModel.fetchUserProfile()
                }
                // Then load listening history
                await viewModel.fetchListeningHistory()
            }
        }
    }
    
    // MARK: - Search Functionality
    
    private func performSearch() {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        
        Task {
            isSearching = true
            showSearchResults = true
            
            do {
                async let songs = musicServiceManager.search(query: searchText)
                async let artists = musicServiceManager.searchArtists(query: searchText)
                async let albums = musicServiceManager.searchAlbums(query: searchText)

                let (songResults, artistResults, albumResults) = try await (songs, artists, albums)
                
                await MainActor.run {
                    var combinedResults: [SearchResult] = []
                    combinedResults.append(contentsOf: songResults.map { .song($0) })
                    combinedResults.append(contentsOf: artistResults.map { .artist($0) })
                    combinedResults.append(contentsOf: albumResults.map { .album($0) })
                    
                    searchResults = combinedResults
                    isSearching = false
                }
            } catch {
                await MainActor.run {
                    searchResults = []
                    isSearching = false
                }
            }
        }
    }
}

// MARK: - Sub-views for Performance

private struct ReviewYourMusicHeaderView: View {
    @Binding var searchText: String
    @Binding var searchFilter: ReviewYourMusicView.SearchFilter
    @Binding var showSearchResults: Bool
    @Binding var searchResults: [ReviewYourMusicView.SearchResult]
    
    var onPerformSearch: () -> Void
    var onDismiss: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Review Your Music")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                }
                
                Spacer()
                
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(.secondary)
                }
            }
            
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 16, weight: .medium))
                
                TextField("Search songs, albums, or artists...", text: $searchText)
                    .textFieldStyle(PlainTextFieldStyle())
                    .font(.system(size: 16))
                    .submitLabel(.search)
                    .onSubmit {
                        onPerformSearch()
                    }
                
                if !searchText.isEmpty {
                    Button(action: {
                        searchText = ""
                        searchResults = []
                        showSearchResults = false
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 16))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(showSearchResults ? Color.blue : Color.clear, lineWidth: 1)
            )

            if !searchText.isEmpty {
                Picker("Filter", selection: $searchFilter) {
                    ForEach(ReviewYourMusicView.SearchFilter.allCases, id: \.self) { scope in
                        Text(scope.rawValue).tag(scope)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 5)
    }
}

private struct ReviewYourMusicContentView: View {
    @ObservedObject var viewModel: ProfileViewModel
    let isPlatformlessUser: Bool
    let showSearchResults: Bool
    let isSearching: Bool
    let filteredResults: [ReviewYourMusicView.SearchResult]
    @Binding var selectedSong: Song?
    @Binding var showActionDialog: Bool

    var body: some View {
        if showSearchResults || isPlatformlessUser {
            SearchResultsListView(isSearching: isSearching, filteredResults: filteredResults)
        } else if viewModel.isLoading {
            LoadingStateView()
        } else if viewModel.listeningHistory.isEmpty {
            RYMEmptyStateView(isPlatformlessUser: isPlatformlessUser)
        } else {
            RecentlyPlayedListView(
                viewModel: viewModel,
                selectedSong: $selectedSong,
                showActionDialog: $showActionDialog
            )
        }
    }
}

// MARK: - Content State Views

private struct SearchResultsListView: View {
    let isSearching: Bool
    let filteredResults: [ReviewYourMusicView.SearchResult]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Search Results")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                
                if isSearching {
                    ProgressView().scaleEffect(0.8)
                }
                
                Spacer()
            }
            .padding(.horizontal, 24)
            
            if filteredResults.isEmpty && !isSearching {
                NoResultsView()
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredResults) { result in
                            let leadingInset: CGFloat = {
                                switch result {
                                case .album(_): return 12
                                default: return 20
                                }
                            }()
                            RYMSearchResultRow(result: result)
                                .padding(.leading, leadingInset)
                                .padding(.trailing, 20)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 20)
                }
            }
        }
    }
}

private struct LoadingStateView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView().scaleEffect(1.2)
            Text("Loading your recent music...")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct RYMEmptyStateView: View {
    let isPlatformlessUser: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))
            Text(isPlatformlessUser ? "Search to Get Started" : "No recent listening history")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.gray)
            Text(isPlatformlessUser ? "Search for any song, album, or artist to write your first review." : "Start listening to music to see your recent songs here")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct NoResultsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))
            Text("No results found")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.gray)
            Text("Try searching with different keywords")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct RecentlyPlayedListView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Binding var selectedSong: Song?
    @Binding var showActionDialog: Bool

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(uniqueRecentHistory(from: viewModel.listeningHistory, limit: 30)) { entry in
                    if let song = entry.song {
                        RecentlyPlayedRow(song: song, timestamp: entry.timestamp)
                            .padding(.horizontal, 20)
                            .onTapGesture {
                                selectedSong = song
                                showActionDialog = true
                            }
                    }
                }
            }
            .padding(.top, 0)
            .padding(.bottom, 8)
        }
        .refreshable {
            await viewModel.fetchListeningHistory()
        }
    }
}

// Dedupe helper for RYM list (one entry per song, newest first)
fileprivate func uniqueRecentHistory(from history: [ListeningHistory], limit: Int) -> [ListeningHistory] {
    var seenSongIds: Set<UUID> = []
    var unique: [ListeningHistory] = []
    for entry in history.sorted(by: { $0.timestamp > $1.timestamp }) {
        guard let song = entry.song else { continue }
        if !seenSongIds.contains(song.id) {
            unique.append(entry)
            seenSongIds.insert(song.id)
            if unique.count >= limit { break }
        }
    }
    return unique
}

// MARK: - Row Views

private struct RYMSearchResultRow: View {
    let result: ReviewYourMusicView.SearchResult

    var body: some View {
        switch result {
        case .song(let song):
            NavigationLink(destination: NewSongDetailView(song: song)) {
                SongResultRow(song: song)
            }
        case .artist(let artist):
            NavigationLink(destination: ArtistDetailView(artistName: artist.name)) {
                ArtistRowView(artistName: artist.name)
            }
        case .album(let album):
            NavigationLink(destination: AlbumDetailView(album: album)) {
                AlbumResultRow(album: album)
            }
        }
    }
}

private struct SongResultRow: View {
    let song: Song

    var body: some View {
        HStack(spacing: 12) {
            MusicArtworkView(song: song)
                .frame(width: 52, height: 52)
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).appTextStyle(.body).foregroundColor(.primary).lineLimit(2)
                Text(song.artist).appTextStyle(.secondary).foregroundColor(.secondary).lineLimit(1)
                if !song.album.isEmpty {
                    Text(song.album).appTextStyle(.caption).foregroundColor(.secondary).lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 2)
        )
        .contentShape(Rectangle())
    }
}



private struct AlbumResultRow: View {
    let album: Album

    var body: some View {
        HStack(spacing: 12) {
            AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
                .frame(width: 52, height: 52)
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(album.title).appTextStyle(.body).foregroundColor(.primary).lineLimit(2)
                Text(album.artist).appTextStyle(.secondary).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 2)
        )
        .contentShape(Rectangle())
    }
}

private struct RecentlyPlayedRow: View {
    let song: Song
    let timestamp: Date

    var body: some View {
        HStack(spacing: 12) {
            MusicArtworkView(song: song)
                .frame(width: 52, height: 52)
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).appTextStyle(.body).foregroundColor(.primary).lineLimit(1)
                Text(song.artist).appTextStyle(.secondary).foregroundColor(.secondary).lineLimit(1)
                Text(formatTimestamp(timestamp)).appTextStyle(.caption).foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 2)
        )
        .contentShape(Rectangle())
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

#Preview {
    ReviewYourMusicView(viewModel: ProfileViewModel.shared)
        .environmentObject(AuthViewModel())
} 
