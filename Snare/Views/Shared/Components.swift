import SwiftUI

struct SongCard: View {
    let song: Song
    let width: CGFloat
    let height: CGFloat
    
    init(song: Song, width: CGFloat = 150, height: CGFloat = 150) {
        self.song = song
        self.width = width
        self.height = height
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray.opacity(0.3)
            }
            .frame(width: width, height: height)
            .cornerRadius(10)
            
            Text(song.title)
                .font(.headline)
                .lineLimit(1)
            
            Text(song.artist)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(width: width)
    }
} 