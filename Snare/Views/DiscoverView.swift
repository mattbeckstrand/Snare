import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class DiscoverViewModel: ObservableObject {
    @Published var recommendations: [Song] = []
    @Published var trendingSongs: [Song] = []
    @Published var selectedGenre: String? = nil
    @Published var isLoading = false
    @Published var error: Error? = nil
    @Published var recentlyPlayed: [Song] = []
    
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    
    let genres = ["Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal", "All"]
    
    init() {
        Task {
            await refreshContent()
        }
    }
    
    func refreshContent() async {
        isLoading = true
        error = nil
        
        do {
            // Fetch recently played from Apple Music
            recentlyPlayed = try await appleMusicService.getRecentlyPlayed(limit: 20)
            
            // Fetch trending songs from Supabase
            await fetchTrendingSongs()
        } catch {
            self.error = error
        }
        
        isLoading = false
    }
    
    func selectGenre(_ genre: String?) {
        selectedGenre = genre
        Task {
            await fetchTrendingSongs()
        }
    }
    
    @MainActor
    private func fetchTrendingSongs() async {
        do {
            trendingSongs = try await supabaseService.fetchTrendingSongsAsync(genre: selectedGenre)
        } catch {
            self.error = error
        }
    }
}

struct DiscoverView: View {
    @StateObject private var viewModel = DiscoverViewModel()
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !viewModel.recentlyPlayed.isEmpty {
                        RecommendationsSection(songs: viewModel.recentlyPlayed)
                    }
                    
                    GenreSelector(selectedGenre: viewModel.selectedGenre) { genre in
                        viewModel.selectGenre(genre)
                    }
                    
                    if !viewModel.trendingSongs.isEmpty {
                        TrendingSongsSection(songs: viewModel.trendingSongs)
                    }
                }
                .padding()
            }
            .navigationTitle("Discover")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        Task {
                            await viewModel.refreshContent()
                        }
                    }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .overlay {
                if viewModel.isLoading {
                    ProgressView()
                }
            }
            .task {
                await viewModel.refreshContent()
            }
        }
    }
}

struct RecommendationsSection: View {
    let songs: [Song]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recommended for You")
                .font(.title2)
                .fontWeight(.bold)
                .padding(.horizontal)
            
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 15) {
                    ForEach(songs) { song in
                        SongCard(song: song)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct GenreSelector: View {
    let selectedGenre: String?
    let action: (String?) -> Void
    
    private let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(genres, id: \.self) { genre in
                    GenreButton(genre: genre, isSelected: genre == selectedGenre) {
                        action(genre == "All" ? nil : genre)
                    }
                }
            }
            .padding(.horizontal)
        }
    }
}

struct TrendingSongsSection: View {
    let songs: [Song]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Trending Songs")
                .font(.title2)
                .fontWeight(.bold)
                .padding(.horizontal)
            
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 15) {
                    ForEach(songs) { song in
                        TrendingSongRow(index: 0, song: song)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct GenreButton: View {
    let genre: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(genre)
                .font(.subheadline)
                .fontWeight(isSelected ? .semibold : .regular)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isSelected ? Color.purple : Color.gray.opacity(0.1))
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(20)
        }
    }
}

struct TrendingSongRow: View {
    let index: Int
    let song: Song
    
    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray
            }
            .frame(width: 60, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.headline)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Text("#\(index + 1)")
                .font(.headline)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal)
    }
}

#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 