import SwiftUI

struct PopularSongCard: View {
    let popularSong: PopularSong
    @State private var selectedSongForDetail: Song? = nil
    
    var body: some View {
        Button(action: {
            selectedSongForDetail = popularSong.song
        }) {
            VStack(alignment: .leading, spacing: 6) {
                // Album art with friend avatars overlay
                ZStack(alignment: .bottomTrailing) {
                    MusicArtworkView(song: popularSong.song)
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    
                    // Friend avatars overlay
                    FriendAvatarsView(friends: popularSong.friendsWhoListened)
                        .padding(.bottom, 4)
                        .padding(.trailing, 4)
                }
                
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