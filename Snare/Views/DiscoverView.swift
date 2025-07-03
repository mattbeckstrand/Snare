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
                    await viewModel.refreshContent()
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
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
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(viewModel.popularSongs.prefix(12)) { popularSong in
                        NavigationLink(destination: PopularSongDetailView(popularSong: popularSong)) {
                            PopularSongCard(popularSong: popularSong)
                        }
                        .buttonStyle(PlainButtonStyle())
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
    @State private var isPressed = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                CachedAsyncImage(urlString: popularSong.song.albumArtUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 20))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
                .frame(height: 140)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                
                // Popular badge (similar to Letterboxd's ratings)
                VStack {
                    HStack {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 8))
                                .foregroundColor(.white)
                            
                            Text("HOT")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.red)
                        )
                        
                        Spacer()
                    }
                    
                    Spacer()
                    
                    // Rating overlay (like Letterboxd)
                    HStack {
                        Spacer()
                        
                        VStack(spacing: 2) {
                            HStack(spacing: 1) {
                                ForEach(0..<5) { index in
                                    Image(systemName: index < Int(popularSong.averageRating.rounded()) ? "star.fill" : "star")
                                        .font(.system(size: 6))
                                        .foregroundColor(.yellow)
                                }
                            }
                            
                            Text(String(format: "%.1f", popularSong.averageRating))
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .padding(4)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.black.opacity(0.7))
                        )
                    }
                }
                .padding(6)
            }
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(popularSong.song.title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                
                Text(popularSong.song.artist)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                
                // Stats row
                HStack(spacing: 8) {
                    HStack(spacing: 2) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.blue)
                        Text("\(popularSong.uniqueListeners)")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundColor(.blue)
                    }
                    
                    HStack(spacing: 2) {
                        Image(systemName: "text.bubble.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.green)
                        Text("\(popularSong.reviewCount)")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundColor(.green)
                    }
                    
                    Spacer()
                }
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

// MARK: - PopularSongDetailView

struct PopularSongDetailView: View {
    let popularSong: PopularSong
    @StateObject private var reviewManager = ReviewManager.shared
    @State private var communityReviews: [UserFavorite] = []
    @State private var isLoadingReviews = false
    @State private var showReviewModal = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header with artwork and info (Letterboxd F1 style)
                headerSection
                
                // Stats section (like Letterboxd's Members/Reviews/Lists)
                statsSection
                
                // Your review section
                yourReviewSection
                
                // Community reviews
                communityReviewsSection
                
                Spacer(minLength: 100)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("")
        .task {
            await loadCommunityReviews()
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: 16) {
            // Album artwork
            CachedAsyncImage(urlString: popularSong.song.albumArtUrl) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } placeholder: {
                Rectangle()
                    .fill(Color.gray.opacity(0.15))
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 60))
                            .foregroundColor(.gray.opacity(0.5))
                    )
            }
            .frame(width: 200, height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 5)
            
            // Song info
            VStack(spacing: 8) {
                Text(popularSong.song.title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                    .multilineTextAlignment(.center)
                
                Text(popularSong.song.artist)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                
                Text(popularSong.song.album)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.gray.opacity(0.8))
            }
            
            // Rating
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(0..<5) { index in
                        Image(systemName: index < Int(popularSong.averageRating.rounded()) ? "star.fill" : "star")
                            .font(.system(size: 16))
                            .foregroundColor(.yellow)
                    }
                }
                
                Text(String(format: "%.1f", popularSong.averageRating))
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.black)
            }
        }
    }
    
    private var statsSection: some View {
        HStack(spacing: 20) {
            StatCard(
                title: "Listeners",
                value: "\(popularSong.uniqueListeners)",
                color: .blue,
                icon: "person.2.fill"
            )
            
            StatCard(
                title: "Reviews",
                value: "\(popularSong.reviewCount)",
                color: .green,
                icon: "text.bubble.fill"
            )
            
            StatCard(
                title: "Plays",
                value: "\(popularSong.listenCount)",
                color: .orange,
                icon: "play.fill"
            )
        }
    }
    
    private var yourReviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Review")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.black)
            
            Button(action: {
                showReviewModal = true
            }) {
                HStack {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 16))
                    Text("Write a review")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color.blue)
                .cornerRadius(25)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $showReviewModal) {
            QuickReviewModal(song: popularSong.song, isPresented: $showReviewModal)
        }
    }
    
    private var communityReviewsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Recent Reviews")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.black)
            
            if isLoadingReviews {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if communityReviews.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    
                    Text("No reviews yet")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.gray)
                    
                    Text("Be the first to review this song!")
                        .font(.system(size: 14))
                        .foregroundColor(.gray.opacity(0.7))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(communityReviews.prefix(10), id: \.id) { review in
                        CommunityReviewCard(review: review)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func loadCommunityReviews() async {
        isLoadingReviews = true
        
        do {
            let reviews = try await ReviewService.shared.fetchReviewsForSong(popularSong.song)
            await MainActor.run {
                self.communityReviews = reviews
                self.isLoadingReviews = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingReviews = false
            }
        }
    }
}

// MARK: - Supporting Views

struct StatCard: View {
    let title: String
    let value: String
    let color: Color
    let icon: String
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(color)
            
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.black)
            
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
        )
    }
}

struct CommunityReviewCard: View {
    let review: UserFavorite
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                // User avatar placeholder
                Circle()
                    .fill(Color.blue.opacity(0.8))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Text("U")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                    )
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("User")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.black)
                    
                    if let rating = review.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { index in
                                Image(systemName: index < rating ? "star.fill" : "star")
                                    .font(.system(size: 10))
                                    .foregroundColor(.yellow)
                            }
                        }
                    }
                }
                
                Spacer()
            }
            
            if let reviewText = review.review, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.system(size: 14))
                    .foregroundColor(.black.opacity(0.8))
                    .lineLimit(3)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.systemGray6))
        )
    }
}

#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 

