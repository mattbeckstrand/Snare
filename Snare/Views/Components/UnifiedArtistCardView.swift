import SwiftUI

struct UnifiedArtistCardView: View {
    let result: DiscoverViewModel.UnifiedSearchResult
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Artist artwork
            if case .artist(let artistName) = result {
                ArtworkView(item: .artist(name: artistName, url: nil))
                    .frame(width: 150, height: 150)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)
                
                // Artist info
                VStack(alignment: .leading, spacing: 2) {
                    Text(artistName)
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .lineLimit(1)
                    
                    Text("Artist")
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
} 