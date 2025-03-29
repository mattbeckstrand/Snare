import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

class DiscoverViewModel: ObservableObject, @unchecked Sendable {
    @Published var trendingSongs: [Song] = []
    @Published var selectedGenre: String? = nil
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    let genres = ["Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal", "All"]
    
    func fetchTrendingSongs() {
        isLoading = true
        error = nil
        
        let genre = selectedGenre == "All" ? nil : selectedGenre
        
        Task {
            do {
                let songs = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchTrendingSongs(genre: genre)
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            }
                        }, receiveValue: { value in
                            continuation.resume(returning: value)
                        })
                        .store(in: &self.cancellables)
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.trendingSongs = songs
                    self?.isLoading = false
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
    
    func selectGenre(_ genre: String) {
        if genre == "All" {
            selectedGenre = nil
        } else {
            selectedGenre = genre
        }
        fetchTrendingSongs()
    }
}

struct DiscoverView: View {
    @StateObject private var viewModel = DiscoverViewModel()
    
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
            VStack(spacing: 0) {
                // Genre selector
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(viewModel.genres, id: \.self) { genre in
                            GenreButton(
                                genre: genre,
                                isSelected: genre == "All" ? viewModel.selectedGenre == nil : viewModel.selectedGenre == genre,
                                action: {
                                    viewModel.selectGenre(genre)
                                }
                            )
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
                
                // Trending songs list
                ZStack {
                    if viewModel.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let error = viewModel.error {
                        VStack {
                            Text("Error loading trending songs")
                                .font(.headline)
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                            Button("Retry") {
                                viewModel.fetchTrendingSongs()
                            }
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                        .padding()
                    } else if viewModel.trendingSongs.isEmpty {
                        Text("No trending songs found")
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 16) {
                                ForEach(Array(viewModel.trendingSongs.enumerated()), id: \.element.id) { index, song in
                                    TrendingSongRow(index: index + 1, song: song)
                                        .padding(.horizontal)
                                }
                            }
                            .padding(.vertical)
                        }
                    }
                }
            }
            .navigationTitle("Discover")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: {
                        viewModel.fetchTrendingSongs()
                    }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        .onAppear {
            viewModel.fetchTrendingSongs()
        }
    }
}

struct GenreButton: View {
    let genre: String
    let isSelected: Bool
    let action: () -> Void
    
    // Helper property for secondary system background
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    var body: some View {
        Button(action: action) {
            Text(genre)
                .fontWeight(isSelected ? .bold : .regular)
                .padding(.vertical, 8)
                .padding(.horizontal, 16)
                .background(isSelected ? Color.purple : secondarySystemBackground)
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(20)
        }
    }
}

struct TrendingSongRow: View {
    let index: Int
    let song: Song
    
    // Helper property for secondary system background
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    private var formattedDuration: String {
        let minutes = Int(song.duration) / 60
        let seconds = Int(song.duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // Rank
            Text("\(index)")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.gray)
                .frame(width: 30)
            
            // Album art
            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray
            }
            .frame(width: 60, height: 60)
            .cornerRadius(8)
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.headline)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .lineLimit(1)
                
                Text(song.album)
                    .font(.caption)
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Song duration
            Text(formattedDuration)
                .font(.caption)
                .foregroundColor(.gray)
            
            // Play button
            Button(action: {
                // TODO: Implement playing the song
            }) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.purple)
            }
        }
        .padding()
        .background(secondarySystemBackground)
        .cornerRadius(12)
    }
}

#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 