import SwiftUI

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