import SwiftUI

public struct ArtistRowView: View {
    let artistName: String
    
    public init(artistName: String) {
        self.artistName = artistName
    }
    
    public var body: some View {
        HStack(spacing: 10) {
            ArtworkView(item: .artist(name: artistName, url: nil))
                .frame(width: 46, height: 46)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.1), radius: 3, x: 0, y: 2)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(artistName)
                    .appTextStyle(.body)
                    .appForeground(AppColors.primary)
                    .lineLimit(1)
                
                Text("Artist")
                    .appTextStyle(.caption)
                    .appForeground(AppColors.secondary)
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .appTextStyle(.caption)
                .appForeground(AppColors.secondary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(Color(.systemGray6))
        .cornerRadius(10)
    }
} 