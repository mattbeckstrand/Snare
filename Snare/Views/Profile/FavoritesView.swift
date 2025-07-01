import SwiftUI

struct FavoritesView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedFavoritesTab: ProfileView.FavoritesTab
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: IdentifiableString?
    @Binding var refreshTrigger: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            // Favorites header
            HStack {
                Text("Favorites")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
            
            // Icon-based favorites navigation
            HStack(spacing: 16) {
                ForEach(ProfileView.FavoritesTab.allCases, id: \.self) { tab in
                    Button(action: { 
                        withAnimation(.easeInOut(duration: 0.25)) {
                            selectedFavoritesTab = tab
                        }
                    }) {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(selectedFavoritesTab == tab ? Color.black : Color.gray.opacity(0.1))
                                    .frame(width: 60, height: 60)
                                
                                Image(systemName: tab.icon)
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundColor(selectedFavoritesTab == tab ? .white : .gray)
                            }
                            
                            Text(tab.label)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundColor(selectedFavoritesTab == tab ? .black : .gray)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            
            // Content based on selection
            VStack(alignment: .leading, spacing: 0) {
                switch selectedFavoritesTab {
                case .songs:
                    FavoriteSongsSection(
                        profileViewModel: profileViewModel,
                        selectedSong: $selectedSong,
                        refreshTrigger: $refreshTrigger
                    )
                case .albums:
                    FavoriteAlbumsSection(
                        profileViewModel: profileViewModel,
                        selectedAlbum: $selectedAlbum,
                        refreshTrigger: $refreshTrigger
                    )
                case .artists:
                    FavoriteArtistsSection(
                        profileViewModel: profileViewModel,
                        selectedArtist: $selectedArtist,
                        refreshTrigger: $refreshTrigger
                    )
                }
            }
            .padding(.top, 16)
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                // Trigger refresh when app becomes active
                refreshTrigger.toggle()
            }
        }
    }
}

