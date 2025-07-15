import SwiftUI

struct ReviewCreationModal: View {
    @Binding var isPresented: Bool
    @ObservedObject var viewModel: ProfileViewModel
    let onReviewAdded: () -> Void
    var preselectedResult: SearchResult? = nil
    
    @State private var searchText = ""
    @State private var searchResults: [SearchResult] = []
    @State private var isLoading = false
    @State private var selectedTab: SearchTab = .songsAndArtists
    @State private var selectedResult: SearchResult? = nil
    
    enum SearchTab: String, CaseIterable {
        case songs = "Songs"
        case albums = "Albums"
        case songsAndArtists = "Songs & Artists"
    }
    
    enum SearchResult: Identifiable {
        case song(Song)
        case album(Album)
        case artist(String)
        
        var id: String {
            switch self {
            case .song(let song): return song.id.uuidString
            case .album(let album): return album.id.uuidString
            case .artist(let name): return "artist-" + name
            }
        }
        
        var title: String {
            switch self {
            case .song(let song): return song.title
            case .album(let album): return album.title
            case .artist(let name): return name
            }
        }
        
        var subtitle: String {
            switch self {
            case .song(let song): return song.artist
            case .album(let album): return album.artist
            case .artist: return "Artist"
            }
        }
        
        var artworkUrl: String {
            switch self {
            case .song(let song): return song.albumArtUrl
            case .album(let album): return album.artworkUrl
            case .artist: return ""
            }
        }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search bar
                searchBar
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                
                // Tab selector
                tabSelector
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                
                // Search results
                searchResultsList
                    .padding(.top, 16)
            }
            .navigationTitle("Add Review")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onChange(of: searchText) { _ in
            performSearch()
        }
        .onAppear {
            if let preselected = preselectedResult {
                selectedResult = preselected
            }
        }
    }
    
    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
                .font(.system(size: 16))
            TextField("Search for \(selectedTab.rawValue.lowercased())...", text: $searchText)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .font(.system(size: 16, design: .rounded))
        }
        .padding(16)
        .background(Color.gray.opacity(0.06))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.1), lineWidth: 1)
        )
    }
    
    private var tabSelector: some View {
        HStack(spacing: 0) {
            ForEach(SearchTab.allCases, id: \.self) { tab in
                Button(action: {
                    selectedTab = tab
                    searchText = ""
                    searchResults = []
                }) {
                    Text(tab.rawValue)
                        .font(.system(size: 16, weight: selectedTab == tab ? .semibold : .regular))
                        .foregroundColor(selectedTab == tab ? Color(hex: "#134074") : .gray)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            Rectangle()
                                .fill(selectedTab == tab ? Color(hex: "#134074").opacity(0.1) : Color.clear)
                        )
                }
            }
        }
        .background(Color.gray.opacity(0.06))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.1), lineWidth: 1)
        )
    }
    
    private var searchResultsList: some View {
        Group {
            if isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Searching...")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else if searchText.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("Search for \(selectedTab.rawValue.lowercased()) to add reviews")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else if searchResults.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No \(selectedTab.rawValue.lowercased()) found")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("Try a different search term")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 60)
            } else {
                List(searchResults) { result in
                    SearchResultRow(
                        result: result,
                        onTap: {
                            addReview(for: result)
                        }
                    )
                }
                .listStyle(PlainListStyle())
            }
        }
    }
    
    private func performSearch() {
        guard !searchText.isEmpty else {
            searchResults = []
            return
        }

        isLoading = true

        Task {
            do {
                let results: [SearchResult]

                switch selectedTab {
                case .songs:
                    let songs = try await MusicServiceManager.shared.search(query: searchText)
                    results = songs.map { SearchResult.song($0) }
                case .albums:
                    let albums = try await unifiedAlbumSearch(query: searchText, limit: 20)
                    results = albums.map { SearchResult.album($0) }
                case .songsAndArtists:
                    let (songs, artists) = try await searchSongsAndArtists(query: searchText)
                    results = songs.map { SearchResult.song($0) } + artists.map { SearchResult.artist($0) }
                }

                await MainActor.run {
                    self.searchResults = results
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.searchResults = []
                    self.isLoading = false
                }
            }
        }
    }

    // Unified album search across Spotify and Apple Music
    private func unifiedAlbumSearch(query: String, limit: Int) async throws -> [Album] {
        async let spotifyAlbums = SpotifyService.shared.searchAlbums(query: query, limit: limit)
        async let appleMusicAlbums = AppleMusicService.shared.searchAlbums(query: query, limit: limit)
        let (spotify, apple) = try await (spotifyAlbums, appleMusicAlbums)
        // Simple deduplication by title and artist
        let all = (spotify + apple)
        var seen = Set<String>()
        let deduped = all.filter { album in
            let key = (album.title.lowercased() + "|" + album.artist.lowercased())
            if seen.contains(key) { return false }
            seen.insert(key)
            return true
        }
        return deduped
    }

    // Unified search for both songs and artists
    private func searchSongsAndArtists(query: String) async throws -> ([Song], [String]) {
        async let songs = MusicServiceManager.shared.search(query: query)
        async let artists = AppleMusicService.shared.searchArtists(query: query, limit: 10)
        let (songResults, artistResults) = try await (songs, artists)
        return (songResults, artistResults)
    }
    
    private func addReview(for result: SearchResult) {
        // Show review creation modal for the selected item
        switch result {
        case .song(let song):
            showReviewModal(for: song)
        case .album(let album):
            showReviewModal(for: album)
        case .artist(let artist):
            showReviewModal(for: artist)
        }
    }
    
    private func showReviewModal(for song: Song) {
        // Create a review modal for the song
        let reviewView = UnifiedReviewView.create(
            for: song,
            isPresented: .constant(true),
            onSuccess: {
                onReviewAdded()
                isPresented = false
            }
        )
        
        // Present the review modal
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            let hostingController = UIHostingController(rootView: reviewView)
            hostingController.modalPresentationStyle = .fullScreen
            window.rootViewController?.present(hostingController, animated: true)
        }
    }
    
    private func showReviewModal(for album: Album) {
        // Create a review modal for the album
        let reviewView = UnifiedReviewView.create(
            for: album,
            isPresented: .constant(true),
            onSuccess: {
                onReviewAdded()
                isPresented = false
            }
        )
        
        // Present the review modal
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            let hostingController = UIHostingController(rootView: reviewView)
            hostingController.modalPresentationStyle = .fullScreen
            window.rootViewController?.present(hostingController, animated: true)
        }
    }

    private func showReviewModal(for artist: String) {
        let reviewView = UnifiedReviewView.create(
            for: artist,
            isPresented: .constant(true),
            onSuccess: {
                onReviewAdded()
                isPresented = false
            }
        )
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            let hostingController = UIHostingController(rootView: reviewView)
            hostingController.modalPresentationStyle = .fullScreen
            window.rootViewController?.present(hostingController, animated: true)
        }
    }
}

// MARK: - Search Result Row
struct SearchResultRow: View {
    let result: ReviewCreationModal.SearchResult
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Artwork
                CachedAsyncImage(urlString: result.artworkUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: iconName)
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 50, height: 50)
                .cornerRadius(8)
                
                // Content info
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(result.subtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Add button
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(Color(hex: "#134074"))
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private var iconName: String {
        switch result {
        case .song: return "music.note"
        case .album: return "opticaldisc"
        case .artist: return "person.fill"
        }
    }
} 