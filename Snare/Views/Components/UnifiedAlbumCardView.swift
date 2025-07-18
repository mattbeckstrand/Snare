import SwiftUI

struct UnifiedAlbumCardView: View {
    let result: DiscoverViewModel.UnifiedSearchResult
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Album artwork
            if case .album(let album) = result {
                AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
                    .frame(width: 150, height: 150)
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)
                
                // Album info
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
    }
} 