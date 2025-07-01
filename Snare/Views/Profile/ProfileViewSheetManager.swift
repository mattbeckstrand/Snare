import SwiftUI

struct ProfileSheetManager: View {
    let sheet: ProfileView.ActiveSheet
    
    @ObservedObject var viewModel: ProfileViewModel
    @Binding var songRatings: [UUID: Int]
    @Binding var albumRatings: [String: Int]
    @Binding var artistRatings: [String: Int]
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: IdentifiableString?
    
    @ViewBuilder
    var body: some View {
        switch sheet {
        case .musicHistory:
            ModernListeningHistoryView(viewModel: viewModel)
        case .editProfile:
            SettingsView()
                .environmentObject(viewModel)
        case .followRequests:
            FollowRequestView()
        case .followers:
            FollowListView(profiles: viewModel.followers, listType: .followers)
        case .following:
            FollowListView(profiles: viewModel.following, listType: .following)
        case .favoriteSongs:
            FavoriteSongsView(
                favoriteSongs: $viewModel.favoriteSongs,
                ratings: $songRatings,
                profileViewModel: viewModel,
                onSelect: { song in selectedSong = song },
                onDelete: { song in
                    Task {
                        await viewModel.removeFavoriteSong(song)
                    }
                },
                onUpdate: {
                    Task {
                        await viewModel.fetchFavorites()
                    }
                }
            )
        case .favoriteAlbums:
            FavoriteAlbumsView(
                favoriteAlbums: $viewModel.favoriteAlbums,
                ratings: $albumRatings,
                profileViewModel: viewModel,
                onSelect: { album in selectedAlbum = album },
                onDelete: { album in
                    Task {
                        await viewModel.removeFavoriteAlbum(album)
                    }
                },
                onUpdate: {
                    Task {
                        await viewModel.fetchFavorites()
                    }
                }
            )
        case .favoriteArtists:
            FavoriteArtistsView(
                favoriteArtists: $viewModel.favoriteArtists,
                ratings: $artistRatings,
                profileViewModel: viewModel,
                onSelect: { artist in selectedArtist = IdentifiableString(artist) },
                onDelete: { artist in
                    Task {
                        await viewModel.removeFavoriteArtist(artist)
                    }
                },
                onUpdate: {
                    Task {
                        await viewModel.fetchFavorites()
                    }
                }
            )
        }
    }
} 
