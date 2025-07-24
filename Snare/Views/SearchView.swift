import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class SearchViewModel: ObservableObject {
    @Published var searchResults: [Song] = []
    @Published var isLoading = false
    @Published var error: Error?
    private var cancellables = Set<AnyCancellable>()
    private let appleMusicService = AppleMusicService.shared
    
    func searchSongs(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        
        
        isLoading = true
        error = nil
        
        Task {
            do {
                let songs = try await appleMusicService.searchSongs(query: query)
                DispatchQueue.main.async {
                    self.searchResults = songs
                    self.isLoading = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.error = error
                    self.isLoading = false
                }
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
        NavigationView {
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
                    } else if viewModel.searchResults.isEmpty && !searchText.isEmpty {
                        Text("No results found")
                            .foregroundColor(.gray)
                            .padding()
                    } else {
                        // Search results
                        LazyVStack(spacing: 12) {
                            ForEach(viewModel.searchResults) { song in
                                SongRow(
                                    song: song,
                                    onAlbumArtTapped: {
                                        selectedSongForDetail = song
                                    }
                                )
                                .padding(.horizontal)
                            }
                        }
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