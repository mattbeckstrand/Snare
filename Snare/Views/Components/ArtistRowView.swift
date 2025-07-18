import SwiftUI

public struct ArtistRowView: View {
    let artistName: String
    
    public init(artistName: String) {
        self.artistName = artistName
    }
    
    public var body: some View {
        Button(action: {
            // Intentionally left blank to allow NavigationLink to handle tap
        }) {
            HStack(spacing: 12) {
                ArtistArtworkView(artistName: artistName)
                    .frame(width: 50, height: 50)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                
                VStack(alignment: .leading, spacing: 2) {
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
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
} 