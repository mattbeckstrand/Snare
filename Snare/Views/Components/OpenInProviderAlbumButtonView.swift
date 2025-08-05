import SwiftUI

/// Reusable component for "Open in Provider" buttons for albums that uses cross-platform linking
struct OpenInProviderAlbumButtonView: View {
    let album: Album
    @Environment(\.openURL) private var openURL
    @State private var providerURL: URL?
    @State private var platformName: String = "Music App"
    @State private var isLoading = false
    
    private let crossPlatformService = CrossPlatformLinkService.shared
    
    var body: some View {
        Group {
            if isLoading {
                // Loading state
                HStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(0.8)
                    
                    Text("Finding link...")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray6))
                )
            } else if let url = providerURL {
                // Button with URL
                Button(action: {
                    openURL(url)
                }) {
                    HStack(spacing: 12) {
                        // Platform-specific icon
                        Image(systemName: platformName == "Spotify" ? "dot.radiowaves.left.and.right" : "applelogo")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(platformName == "Spotify" ? .green : .primary)
                        
                        Text("Open in \(platformName)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Spacer()
                        
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .task {
            await loadCrossPlatformLink()
        }
    }
    
    private func loadCrossPlatformLink() async {
        isLoading = true
        
        let result = await crossPlatformService.getAlbumLink(for: album)
        
        await MainActor.run {
            self.providerURL = result.url
            self.platformName = result.platformName
            self.isLoading = false
        }
    }
}

#Preview {
    let sampleAlbum = Album(
        id: UUID(),
        title: "Sample Album",
        artist: "Sample Artist",
        artworkUrl: "",
        releaseDate: Date(),
        totalTracks: 10,
        genres: [],
        createdAt: Date(),
        appleMusicId: nil,
        spotifyId: "sample_spotify_id",
        previewUrl: nil,
        externalUrls: nil
    )
    
    OpenInProviderAlbumButtonView(album: sampleAlbum)
        .padding()
}
