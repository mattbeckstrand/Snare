import SwiftUI

struct ProfileSheetManager: View {
    let sheet: ProfileView.ActiveSheet
    
    @ObservedObject var viewModel: ProfileViewModel
    @Binding var songRatings: [UUID: Double]
    @Binding var albumRatings: [String: Double]
    @Binding var artistRatings: [String: Double]
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: String?
    @EnvironmentObject var authViewModel: AuthViewModel
    
    @ViewBuilder
    var body: some View {
        switch sheet {
        case .musicHistory:
            ModernListeningHistoryView(viewModel: viewModel)
        case .recentlyPlayed:
            RecentlyPlayedView(viewModel: viewModel)
                .environmentObject(authViewModel)
        case .editProfile:
            SettingsView()
                .environmentObject(viewModel)
        case .followRequests:
            NotificationView()
                .environmentObject(DeepLinkService.shared)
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
                        await viewModel.fetchData()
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
                        await viewModel.fetchData()
                    }
                }
            )
        case .favoriteArtists:
            FavoriteArtistsView(
                favoriteArtists: $viewModel.favoriteArtists,
                ratings: $artistRatings,
                profileViewModel: viewModel,
                onSelect: { artist in selectedArtist = artist },
                onDelete: { artist in
                    Task {
                        await viewModel.removeFavoriteArtist(artist)
                    }
                },
                onUpdate: {
                    Task {
                        await viewModel.fetchData()
                    }
                }
            )
        }
    }
} 
