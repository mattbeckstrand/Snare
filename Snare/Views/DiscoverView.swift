import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class DiscoverViewModel: ObservableObject {
    @Published var recommendations: [Song] = []
    @Published var recentlyPlayed: [Song] = []
    @Published var trendingAlbums: [Album] = []
    @Published var friendsActivity: [ListeningHistory] = []
    @Published var selectedGenre: String? = nil
    @Published var isLoading = false
    @Published var error: Error? = nil
    @Published var searchText: String = ""
    @Published var searchResults: [Song] = []
    @Published var isSearching = false
    @Published var showingSearch = false
    
    private var currentUserID: UUID?
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    
    let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
    init() {
        Task {
            await loadCurrentUser()
            await refreshContent()
        }
    }
    
    func loadCurrentUser() async {
        do {
            let userId = try await ProfileService.shared.getCurrentUserId()
            await MainActor.run {
                self.currentUserID = userId
            }
        } catch {
            await MainActor.run {
                self.currentUserID = nil
            }
        }
    }
    
    func refreshContent() async {
        isLoading = true
        error = nil
        
        // Fetch recently played tracks
        await fetchRecentlyPlayed()
        await fetchFriendsActivity()
        
        // Mock trending albums for demo
        trendingAlbums = []
        
        isLoading = false
    }
    
    func selectGenre(_ genre: String?) {
        selectedGenre = genre
        Task {
            await fetchRecentlyPlayed()
        }
    }
    
    @MainActor
    private func fetchRecentlyPlayed() async {
        guard let currentUserID = currentUserID else {
            recentlyPlayed = []
            return
        }
        
        do {
            let history = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 20)
            
            var uniqueSongs: [Song] = []
            var seenSongIDs = Set<UUID>()
            
            for entry in history {
                if let song = entry.song, !seenSongIDs.contains(song.id) {
                    uniqueSongs.append(song)
                    seenSongIDs.insert(song.id)
                }
            }
            
            await MainActor.run {
                self.recentlyPlayed = uniqueSongs
            }
        } catch {
            print("Failed to fetch recently played: \(error)")
            recentlyPlayed = []
        }
    }
    
    @MainActor
    private func fetchFriendsActivity() async {
        do {
            friendsActivity = try await supabaseService.fetchFriendsListeningActivityAsync()
        } catch {
            print("Failed to fetch friends activity: \(error)")
            // Don't set error for friends activity failure, just use empty array
            friendsActivity = []
        }
    }
    
    func searchMusic(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        isSearching = true
        Task {
            do {
                // Search both Apple Music and Spotify
                let appleResults = try await appleMusicService.searchSongs(query: query, limit: 20)
                let spotifyResults = try await SpotifyService.shared.searchSongs(query: query, limit: 20)
                
                await MainActor.run {
                    // Combine and deduplicate results based on ID
                    var combined = appleResults + spotifyResults
                    var seen = Set<UUID>()
                    combined = combined.filter { song in
                        if seen.contains(song.id) {
                            return false
                        } else {
                            seen.insert(song.id)
                            return true
                        }
                    }
                    self.searchResults = Array(combined.prefix(30))
                    self.isSearching = false
                }
            } catch {
                await MainActor.run {
                    self.isSearching = false
                    self.error = error
                }
            }
        }
    }
}

struct DiscoverView: View {
    @StateObject private var viewModel = DiscoverViewModel()
    @State private var scrollOffset: CGFloat = 0
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Header with search
                        headerSection
                            .offset(y: -scrollOffset * 0.2)
                        
                        if viewModel.showingSearch {
                            searchSection
                        } else {
                            // Main content
                            mainContent
                                .padding(.top, 20)
                        }
                    }
                }
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    scrollOffset = value
                }
                .refreshable {
                    await viewModel.refreshContent()
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
    
    private var headerSection: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Discover")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Find new music & friends")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Button(action: {
                    Task {
                        await viewModel.refreshContent()
                    }
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.black)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            
            // Search bar
            searchBar
        }
        .background(Color.white)
    }
    
    private var searchBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.gray)
                
                TextField("Search music, albums, artists...", text: $viewModel.searchText)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .onChange(of: viewModel.searchText) { newValue in
                        viewModel.showingSearch = !newValue.isEmpty
                        if !newValue.isEmpty {
                            viewModel.searchMusic(query: newValue)
                        }
                    }
                
                if !viewModel.searchText.isEmpty {
                    Button(action: {
                        viewModel.searchText = ""
                        viewModel.showingSearch = false
                        viewModel.searchResults = []
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.08))
            )
        }
        .padding(.horizontal, 20)
    }
    
    private var searchSection: some View {
        VStack(spacing: 20) {
            if viewModel.isSearching {
                HStack {
                    LoadingView()
                        .scaleEffect(0.8)
                    Text("Searching...")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .padding(.top, 40)
            } else if viewModel.searchResults.isEmpty && !viewModel.searchText.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 48))
                        .foregroundColor(.gray.opacity(0.5))
                    
                    Text("No results found")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Try searching for different keywords")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .padding(.top, 60)
            } else {
                searchResultsGrid
            }
        }
    }
    
    private var searchResultsGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
            ForEach(viewModel.searchResults) { song in
                SongCard(song: song, width: 160, height: 160)
                    .onTapGesture {
                        // Handle song selection
                    }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    @ViewBuilder
    private var mainContent: some View {
        VStack(spacing: 32) {
            // Genre stories
            genreStoriesSection
            
            // Friends activity
            if !viewModel.friendsActivity.isEmpty {
                friendsActivitySection
            }
            
            // Trending music grid
            trendingMusicSection
            
            // For you section
            forYouSection
        }
    }
    
    private var genreStoriesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Genres")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
            }
            .padding(.horizontal, 20)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(viewModel.genres, id: \.self) { genre in
                        GenreStoryCard(
                            genre: genre,
                            isSelected: viewModel.selectedGenre == genre
                        ) {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                                viewModel.selectGenre(genre == "All" ? nil : genre)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    private var friendsActivitySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Friends Activity")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                Button(action: {
                    // Navigate to full activity
                }) {
                    Text("View All")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.gray)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 20)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(viewModel.friendsActivity.prefix(10)) { activity in
                        if let userProfile = activity.user, let song = activity.song {
                            FriendsActivityRow(user: User(from: userProfile), song: song, timestamp: activity.timestamp)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    private var trendingMusicSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Recently Played")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
            }
            .padding(.horizontal, 20)
            
            if viewModel.recentlyPlayed.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "clock")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    
                    Text("No recent activity")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
                    ForEach(viewModel.recentlyPlayed.prefix(6)) { song in
                        RecentlyPlayedSongCard(song: song)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    private var forYouSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("For You")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
            }
            .padding(.horizontal, 20)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(viewModel.recommendations) { song in
                        SongCard(song: song, width: 160, height: 160)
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
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(isSelected ? .black : .gray)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
    }
}

// FriendActivityCard is defined in HomeView.swift and imported automatically

struct RecentlyPlayedSongCard: View {
    let song: Song
    @State private var isPressed = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 32))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Recently played badge
                VStack {
                    HStack {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.fill")
                                .font(.system(size: 10))
                                .foregroundColor(.white)
                            
                            Text("RECENT")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(Color.blue)
                        )
                        
                        Spacer()
                    }
                    
                    Spacer()
                }
                .padding(8)
            }
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
        }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = false
                }
            }
        }
    }
}

// ScrollOffsetPreferenceKey is defined in HomeView.swift and shared across views

#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 
