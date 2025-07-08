import SwiftUI

struct FavoritesView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedFavoritesTab: ProfileView.FavoritesTab
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: String?
    @Binding var refreshTrigger: Bool
    @Binding var showSongReviews: Bool
    @Binding var showAlbumReviews: Bool
    @Binding var showArtistReviews: Bool
    @Binding var startingSong: Song?
    @Binding var startingAlbum: Album?
    @Binding var startingArtist: String?
    var homeViewModel: HomeViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            // Clean header with context-aware search
            HStack {
                Text("Favorites")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                // Context-aware search icon
                Button(action: {
                    toggleSearchForCurrentTab()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16, weight: .medium))
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(.blue)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(20)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            
            // Instagram-style tab bar
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(ProfileView.FavoritesTab.allCases, id: \.self) { tab in
                        Button(action: { 
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedFavoritesTab = tab
                            }
                        }) {
                            VStack(spacing: 0) {
                                Image(systemName: getInstagramIcon(for: tab))
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundColor(selectedFavoritesTab == tab ? .black : .gray)
                                    .frame(height: 44)
                                
                                // Instagram-style underline indicator
                                Rectangle()
                                    .fill(selectedFavoritesTab == tab ? Color.black : Color.clear)
                                    .frame(height: 1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                
                // Bottom border for the tab bar
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 1)
            }
            
            // Content based on selection
            VStack(alignment: .leading, spacing: 0) {
                switch selectedFavoritesTab {
                case .songs:
                    FavoriteSongsSection(
                        profileViewModel: profileViewModel,
                        selectedSong: $selectedSong,
                        refreshTrigger: $refreshTrigger,
                        showSongReviews: $showSongReviews,
                        startingSong: $startingSong,
                        homeViewModel: homeViewModel
                    )
                case .albums:
                    FavoriteAlbumsSection(
                        profileViewModel: profileViewModel,
                        selectedAlbum: $selectedAlbum,
                        refreshTrigger: $refreshTrigger,
                        showAlbumReviews: $showAlbumReviews,
                        startingAlbum: $startingAlbum,
                        homeViewModel: homeViewModel
                    )
                case .artists:
                    FavoriteArtistsSection(
                        profileViewModel: profileViewModel,
                        selectedArtist: $selectedArtist,
                        refreshTrigger: $refreshTrigger,
                        showArtistReviews: $showArtistReviews,
                        startingArtist: $startingArtist,
                        homeViewModel: homeViewModel
                    )
                }
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                // Trigger refresh when app becomes active
                refreshTrigger.toggle()
            }
        }
        .onChange(of: selectedFavoritesTab) { _ in
            // Hide search when switching tabs
            profileViewModel.isSongSearchActive = false
            profileViewModel.isAlbumSearchActive = false
            profileViewModel.isArtistSearchActive = false
            profileViewModel.songSearchText = ""
            profileViewModel.albumSearchText = ""
            profileViewModel.artistSearchText = ""
            profileViewModel.debouncedSongResults = []
            profileViewModel.debouncedAlbumResults = []
            profileViewModel.debouncedArtistResults = []
        }
    }
    
    // Context-aware search toggle
    private func toggleSearchForCurrentTab() {
        // Check if any search is currently active
        let isAnySearchActive = profileViewModel.isSongSearchActive || profileViewModel.isAlbumSearchActive || profileViewModel.isArtistSearchActive
        
        if isAnySearchActive {
            // Hide search - clear all search states
            profileViewModel.isSongSearchActive = false
            profileViewModel.isAlbumSearchActive = false
            profileViewModel.isArtistSearchActive = false
            profileViewModel.songSearchText = ""
            profileViewModel.albumSearchText = ""
            profileViewModel.artistSearchText = ""
            profileViewModel.debouncedSongResults = []
            profileViewModel.debouncedAlbumResults = []
            profileViewModel.debouncedArtistResults = []
        } else {
            // Show search - activate for current tab
            switch selectedFavoritesTab {
            case .songs:
                profileViewModel.isSongSearchActive = true
                profileViewModel.songSearchText = "" // Trigger search with empty string
            case .albums:
                profileViewModel.isAlbumSearchActive = true
                profileViewModel.albumSearchText = "" // Trigger search with empty string
            case .artists:
                profileViewModel.isArtistSearchActive = true
                profileViewModel.artistSearchText = "" // Trigger search with empty string
            }
        }
    }
    
    // Original icons that match the content type
    private func getInstagramIcon(for tab: ProfileView.FavoritesTab) -> String {
        switch tab {
        case .songs:
            return "music.note"
        case .albums:
            return "square.stack"  // Back to original album icon
        case .artists:
            return "person.2.fill"  // Back to original artist icon
        }
    }
}

