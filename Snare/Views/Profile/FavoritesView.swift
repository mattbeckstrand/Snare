import SwiftUI

struct FavoritesView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedFavoritesTab: ProfileView.FavoritesTab
    @Binding var selectedSong: Song?
    @Binding var showSongDetail: Bool
    @Binding var selectedAlbum: Album?
    @Binding var showAlbumDetail: Bool
    @Binding var selectedArtist: IdentifiableString?
    @Binding var showArtistDetail: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Favorites picker
            Picker("Favorites", selection: $selectedFavoritesTab) {
                ForEach(ProfileView.FavoritesTab.allCases, id: \.self) { tab in
                    Text(tab.label).tag(tab)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal, 20)
            
            // Content based on picker
            VStack(alignment: .leading, spacing: 12) {
                switch selectedFavoritesTab {
                case .songs:
                    favoritesGrid(
                        title: "Favorite Songs",
                        items: profileViewModel.favoriteSongs,
                        onSelect: { song in selectedSong = song; showSongDetail = true },
                        content: { song in SongCardView(song: song) }
                    )
                case .albums:
                    favoritesGrid(
                        title: "Favorite Albums",
                        items: profileViewModel.favoriteAlbums,
                        onSelect: { album in selectedAlbum = album; showAlbumDetail = true },
                        content: { album in AlbumCardView(album: album) }
                    )
                case .artists:
                    favoritesGrid(
                        title: "Favorite Artists",
                        items: profileViewModel.favoriteArtists.map { IdentifiableString($0) },
                        onSelect: { artist in selectedArtist = artist; showArtistDetail = true },
                        content: { artist in ArtistCardView(artistName: artist.value) }
                    )
                }
            }
            .padding(.top, 20)
        }
    }

    private func favoritesGrid<T: Identifiable, V: View>(
        title: String,
        items: [T],
        onSelect: @escaping (T) -> Void,
        @ViewBuilder content: @escaping (T) -> V
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(.black)
                .padding(.horizontal, 20)
            
            if items.isEmpty {
                Text("No favorites yet.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(items) { item in
                            Button(action: { onSelect(item) }) {
                                content(item)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }
}

// TODO: These Card views are likely defined elsewhere, so you might need to adjust this.
// For now, I'm adding placeholder implementations.

struct AlbumCardView: View {
    let album: Album
    var body: some View { Text(album.title) }
}

struct ArtistCardView: View {
    let artistName: String
    var body: some View { Text(artistName) }
} 