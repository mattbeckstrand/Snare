import SwiftUI

struct AlbumRowView: View {
    let album: Album
    
    var body: some View {
        HStack(spacing: 12) {
            AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
                .frame(width: 50, height: 50)
                .cornerRadius(6)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title)
                    .appTextStyle(.body)
                    .appForeground(AppColors.primary)
                    .lineLimit(1)
                
                Text(album.artist)
                    .appTextStyle(.caption)
                    .appForeground(AppColors.secondary)
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .appTextStyle(.caption)
                .appForeground(AppColors.secondary)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}