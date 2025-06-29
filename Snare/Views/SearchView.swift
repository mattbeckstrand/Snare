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
    let timestamp: Date?
    let source: String?
    
    // Convenience initializer for simple usage without timestamp/source
    init(song: Song) {
        self.song = song
        self.timestamp = nil
        self.source = nil
    }
    
    // Full initializer for usage with timestamp and source
    init(song: Song, timestamp: Date?, source: String?) {
        self.song = song
        self.timestamp = timestamp
        self.source = source
    }
    
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    // Computed property to get the appropriate artwork URL based on source
    private var artworkURL: URL? {
        // If we have a source, use it to determine the appropriate artwork URL
        if let source = source {
            switch source.lowercased() {
            case "spotify":
                // For Spotify, use the albumArtUrl directly if it's a valid URL
                if song.albumArtUrl.hasPrefix("http") {
                    return URL(string: song.albumArtUrl)
                }
                return nil
            case "apple_music", "applemusic":
                // For Apple Music, use the albumArtUrl directly if it's a valid URL
                if song.albumArtUrl.hasPrefix("http") {
                    return URL(string: song.albumArtUrl)
                }
                return nil
            default:
                // For unknown sources, fall back to the song's artworkURL
                return song.artworkURL
            }
        }
        
        // Default to the song's artworkURL
        return song.artworkURL
    }
    
    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: artworkURL) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.3))
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 20))
                            .foregroundColor(.gray)
                    )
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.headline)
                    .lineLimit(1)
                
                HStack {
                    Text(song.artist)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .lineLimit(1)
                    
                    if let source = source {
                        Spacer()
                        Text(source.capitalized)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.gray.opacity(0.2))
                            .cornerRadius(4)
                    }
                }
                
                if let timestamp = timestamp {
                    Text(timestamp, style: .relative)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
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