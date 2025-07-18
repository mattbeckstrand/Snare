import SwiftUI

struct UnifiedGridCardView: View {
    let result: DiscoverViewModel.UnifiedSearchResult
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Artwork
            artworkView
                .frame(width: 150, height: 150)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)
            
            // Content info
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .appTextStyle(.secondary)
                    .appForeground(AppColors.primary)
                    .lineLimit(1)
                
                HStack(spacing: 4) {
                    Text(result.subtitle)
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                        .lineLimit(1)
                    
                    Text("•")
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                    
                    Text(result.type)
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                }
            }
        }
    }
    
    @ViewBuilder
    private var artworkView: some View {
        switch result {
        case .song(let song):
            MusicArtworkView(song: song)
        case .album(let album):
            AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
        case .artist(let artistName):
            ArtistArtworkView(artistName: artistName)
        }
    }
} 