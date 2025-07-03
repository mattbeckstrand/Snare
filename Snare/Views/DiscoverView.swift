import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct DiscoverView: View {
    @StateObject private var viewModel = DiscoverViewModel()
    @State private var scrollOffset: CGFloat = 0
    @State private var selectedSongForPreview: Song? = nil
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Header with search
                        DiscoverHeaderView(viewModel: viewModel)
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
                    await viewModel.refreshContentForced()
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            Task {
                if SyncManager.shared.needsSync {
                    await SyncManager.shared.quickSync()
                }
            }
        }
        .sheet(item: $selectedSongForPreview) { song in
            SongPreviewModal(
                song: song,
                isOwner: true,
                isPresented: .constant(true),
                onAddReview: {
                    // Logic is inside the modal
                },
                onViewDetails: {
                    selectedSongForPreview = nil
                    // TODO: Handle navigation to full details
                },
                onShare: {
                    selectedSongForPreview = nil
                },
                onAddToFavorites: {
                    Task {
                        await ProfileViewModel.shared.addFavoriteSong(song)
                    }
                }
            )
        }
    }
    
    private var headerSection: some View {
        DiscoverHeaderView(viewModel: viewModel)
    }
    
    private var searchSection: some View {
        VStack(spacing: 20) {
            if viewModel.isSearching {
                ProgressView().padding(.top, 40)
            } else {
                switch viewModel.searchScope {
                case .music:
                    if viewModel.searchResults.isEmpty && !viewModel.searchText.isEmpty {
                        emptyResultsView(for: .music)
                    } else {
                        musicResultsGrid
                    }
                case .people:
                    if viewModel.userSearchResults.isEmpty && !viewModel.searchText.isEmpty {
                        emptyResultsView(for: .people)
                    } else {
                        peopleResultsList
                    }
                }
            }
        }
    }
    
    private var musicResultsGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
            ForEach(viewModel.searchResults) { song in
                SongCardView(song: song)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    private var peopleResultsList: some View {
        VStack {
            ForEach(viewModel.userSearchResults) { user in
                NavigationLink(destination: UserProfileView(userID: UUID(uuidString: user.id) ?? UUID())) {
                    UserRowView(user: user)
                        .padding(.vertical, 4)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    @ViewBuilder
    private func emptyResultsView(for scope: DiscoverViewModel.SearchScope) -> some View {
        VStack(spacing: 16) {
            Image(systemName: scope == .music ? "music.note.list" : "person.3.fill")
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))
            
            Text("No results found")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundColor(.black)
            
            Text(scope == .music ? "Try searching for different keywords" : "Try searching for a different username")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
        }
        .padding(.top, 60)
    }
    
    @ViewBuilder
    private var mainContent: some View {
        VStack(spacing: 32) {
            // Genre stories
            genreStoriesSection
            
            // Popular this week - Letterboxd style
            popularThisWeekSection
            
            // Following activity
            if !viewModel.followingActivity.isEmpty {
                followingActivitySection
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
    
    private var followingActivitySection: some View {
        VStack(alignment: .leading) {
            Text("Following Activity")
                .font(.headline)
                .padding(.horizontal)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(viewModel.followingActivity.prefix(10)) { activity in
                        if let userProfile = activity.user, let song = activity.song {
                            let user = User(from: userProfile)
                            NavigationLink(destination: UserProfileView(userID: UUID(uuidString: user.id) ?? UUID())) {
                                ActivityRow(user: user, song: song, timestamp: activity.timestamp)
                            }
                        }
                    }
                }
                .padding(.horizontal)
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
                        Button(action: {
                            selectedSongForPreview = song
                        }) {
                            RecentlyPlayedSongCard(song: song)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    private var popularThisWeekSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Popular this week")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
            }
            .padding(.horizontal, 20)
            
            if viewModel.isLoadingPopular {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else if viewModel.popularSongs.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "chart.bar")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    
                    Text("No popular music yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(viewModel.popularSongs.prefix(12)) { popularSong in
                        PopularSongCard(popularSong: popularSong)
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
                CachedAsyncImage(urlString: song.albumArtUrl) { image in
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

// MARK: - PopularSongCard

struct PopularSongCard: View {
    let popularSong: PopularSong
    @State private var selectedSongForDetail: Song? = nil
    
    var body: some View {
        Button(action: {
            selectedSongForDetail = popularSong.song
        }) {
            VStack(alignment: .leading, spacing: 6) {
                // Album art - clean and simple like favorites page
                CachedAsyncImage(urlString: popularSong.song.albumArtUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
                        )
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                
                // Song info below image - clean and minimal
                VStack(alignment: .leading, spacing: 2) {
                    Text(popularSong.song.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(popularSong.song.artist)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    // Simple listener count
                    if popularSong.uniqueListeners > 0 {
                        Text("\(popularSong.uniqueListeners) listeners")
                            .font(.system(size: 9))
                            .foregroundColor(.gray)
                    }
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
        .sheet(item: $selectedSongForDetail) { song in
            SongPreviewModal(
                song: song,
                isOwner: false,
                isPresented: .constant(true),
                onAddReview: { },
                onViewDetails: {
                    selectedSongForDetail = nil
                },
                onShare: {
                    selectedSongForDetail = nil
                },
                onAddToFavorites: {
                    Task {
                        await ProfileViewModel.shared.addFavoriteSong(song)
                    }
                }
            )
        }
    }
}



#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 

