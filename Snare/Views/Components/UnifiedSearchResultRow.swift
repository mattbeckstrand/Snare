import SwiftUI

struct UnifiedSearchResultRow: View {
    let result: DiscoverViewModel.UnifiedSearchResult
    
    var body: some View {
        HStack(spacing: 12) {
            // Artwork
            artworkView
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            // Content
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .appTextStyle(.body)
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
            
            Spacer()
            
            // Chevron
            Image(systemName: "chevron.right")
                .appTextStyle(.caption)
                .appForeground(AppColors.secondary)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private var artworkView: some View {
        switch result {
        case .song(let song):
            ArtworkView(item: .song(song))
        case .album(let album):
            ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl))
        case .artist(let artistName):
            ArtworkView(item: .artist(name: artistName, url: nil))
        }
    }
} 