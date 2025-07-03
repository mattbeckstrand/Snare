import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct DiscoverView: View {
    @ObservedObject private var viewModel = DiscoverViewModel.shared
    @State private var selectedSongForPreview: Song? = nil
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Search bar at top
                    searchBarSection
                        .background(Color.white)
                        .zIndex(1)
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if viewModel.showingSearch {
                                searchSection
                            } else {
                                // Main content
                                mainContent
                                    .padding(.top, 20)
                            }
                        }
                    }
                    .refreshable {
                        await viewModel.refreshContent()
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            Task {
                await viewModel.loadInitialDataIfNeeded()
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
    
    private var searchBarSection: some View {
        VStack(spacing: 16) {
            // Search bar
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
                                viewModel.search(query: newValue)
                            }
                        }
                    
                    if !viewModel.searchText.isEmpty {
                        Button(action: {
                            viewModel.searchText = ""
                            viewModel.showingSearch = false
                            viewModel.searchResults = []
                            viewModel.userSearchResults = []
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
                        .fill(Color.gray.opacity(0.1))
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)

            // Scope Picker
            Picker("Search Scope", selection: $viewModel.searchScope) {
                ForEach(DiscoverViewModel.SearchScope.allCases, id: \.self) { scope in
                    Text(scope.rawValue).tag(scope)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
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
    

    
    private var popularThisWeekSection: some View {
        PopularThisWeekSection()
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



// ScrollOffsetPreferenceKey is defined in HomeView.swift and shared across views





#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 

