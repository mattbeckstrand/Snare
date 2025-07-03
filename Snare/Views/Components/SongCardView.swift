import SwiftUI

public struct SongCardView: View {
    let song: Song
    
    public init(song: Song) {
        self.song = song
    }
    
    public var body: some View {
        NavigationLink(destination: NewSongDetailView(song: song)) {
            VStack(alignment: .leading, spacing: 8) {
                MusicArtworkView(song: song)
                    .frame(width: 160, height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
                
                Text(song.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            .frame(width: 160)
        }
        .buttonStyle(PlainButtonStyle())
    }
} 
