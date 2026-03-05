import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class SearchViewModel: ObservableObject {
    enum SearchFilter: String, CaseIterable {
        case all = "All"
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

    @Published var searchResults: [SearchResult] = []
    @Published var searchFilter: SearchFilter = .all
    @Published var isLoading = false
    @Published var error: Error?
    private var cancellables = Set<AnyCancellable>()
    private let musicServiceManager = MusicServiceManager.shared
    
    func searchSongs(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        isLoading = true
        error = nil
        
        Task {
            do {
                async let songs = UnifiedSongService.shared.searchSongs(query: query)
                async let artists = musicServiceManager.searchArtists(query: query)
                async let albums = musicServiceManager.searchAlbums(query: query)
                
                let (songResults, artistResults, albumResults) = try await (songs, artists, albums)
                
                await MainActor.run {
                    var combinedResults: [SearchResult] = []
                    combinedResults.append(contentsOf: songResults.map { .song($0) })
                    combinedResults.append(contentsOf: artistResults.map { .artist($0) })
                    combinedResults.append(contentsOf: albumResults.map { .album($0) })
                    
                    self.searchResults = combinedResults
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.error = error
                    self.isLoading = false
                }
            }
        }
    }

    var filteredResults: [SearchResult] {
        switch searchFilter {
        case .all:
            return searchResults
        case .songs:
            return searchResults.filter {
                if case .song = $0 { return true }
                return false
            }
        case .albums:
            return searchResults.filter {
                if case .album = $0 { return true }
                return false
            }
        case .artists:
            return searchResults.filter {
                if case .artist = $0 { return true }
                return false
            }
        }
    }
}

struct SearchView: View {
    @StateObject private var viewModel = SearchViewModel()
    @State private var searchText = ""
    @State private var selectedGenre: String? = nil
    @State private var showingAllGenres = false
    @State private var selectedSongForDetail: Song? = nil
    
    // Helper properties for colors
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Search bar
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                        
                        TextField("Search songs", text: $searchText)
                            .onChange(of: searchText) { newValue in
                                viewModel.searchSongs(query: newValue)
                            }
                        
                        if !searchText.isEmpty {
                            Button(action: {
                                searchText = ""
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding()
                    .background(secondarySystemBackground)
                    .cornerRadius(10)
                    .padding(.horizontal)

                    // Filter Picker
                    if !searchText.isEmpty {
                        Picker("Filter", selection: $viewModel.searchFilter) {
                            ForEach(SearchViewModel.SearchFilter.allCases, id: \.self) { scope in
                                Text(scope.rawValue).tag(scope)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .padding(.horizontal)
                    }
                    
                    // Error message
                    if let error = viewModel.error {
                        Text(error.localizedDescription)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    
                    if viewModel.isLoading {
                        ProgressView()
                            .padding()
                    } else if viewModel.filteredResults.isEmpty && !searchText.isEmpty {
                        Text("No results found for \"\(searchText)\"")
                            .foregroundColor(.gray)
                            .padding()
                    } else {
                        // Search results
                        LazyVStack(spacing: 12) {
                            ForEach(viewModel.filteredResults) { result in
                                switch result {
                                case .song(let song):
                                    SongRow(
                                        song: song,
                                        onAlbumArtTapped: {
                                            selectedSongForDetail = song
                                        }
                                    )
                                case .artist(let artist):
                                    NavigationLink(destination: ArtistDetailView(artistName: artist.name)) {
                                        ArtistRowView(artistName: artist.name)
                                    }
                                case .album(let album):
                                    NavigationLink(destination: AlbumDetailView(album: album)) {
                                        AlbumRowView(album: album)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            }
            .navigationTitle("Search")
            .background(
                NavigationLink(
                    destination: Group {
                        if let song = selectedSongForDetail {
                            NewSongDetailView(song: song)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedSongForDetail != nil },
                        set: { if !$0 { selectedSongForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            )
        }
    }
}

#Preview {
    SearchView()
} 