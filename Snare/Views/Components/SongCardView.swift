import SwiftUI

public struct SongCardView: View {
    let song: Song
    
    public init(song: Song) {
        self.song = song
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let artworkURL = song.artworkURL {
                CachedAsyncImage(urlString: artworkURL.absoluteString) { image in
                    image.resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 160, height: 160)
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .frame(width: 160, height: 160)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 40))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 160, height: 160)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 40))
                            .foregroundColor(.gray.opacity(0.5))
                    )
            }
            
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
} 
