import SwiftUI

public struct AlbumCardView: View {
    let album: Album
    
    init(album: Album) {
        self.album = album
    }
    
    public var body: some View {
        Button(action: {
            // Intentionally left blank to allow NavigationLink to handle tap
        }) {
            VStack(alignment: .leading, spacing: 8) {
                AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
                    .frame(width: 150, height: 150)
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title)
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .lineLimit(1)
                    
                    Text(album.artist)
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
} 