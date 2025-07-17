import SwiftUI

public struct SongCardView: View {
    let song: Song
    
    public init(song: Song) {
        self.song = song
    }
    
    public var body: some View {
        Button(action: {
            // Intentionally left blank to allow NavigationLink to handle tap
        }) {
            VStack(alignment: .leading, spacing: 8) {
                MusicArtworkView(song: song)
                    .frame(width: 150, height: 150)
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .lineLimit(1)
                    
                    Text(song.artist)
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}
