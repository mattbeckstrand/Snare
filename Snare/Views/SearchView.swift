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
                                SongRow(song: song)
                                    .padding(.horizontal)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Search")
        }
    }
}

struct SongRow: View {
    let song: Song
    
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.headline)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(systemBackground)
        .cornerRadius(12)
    }
}

#Preview {
    SearchView()
} 