import SwiftUI

/// Reusable component for "Open in Provider" buttons for albums that uses cross-platform linking
struct OpenInProviderAlbumButtonView: View {
    let album: Album
    var compact: Bool = false
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var providerURL: URL?
    @State private var platformName: String = "Music App"
    @State private var isLoading = false
    
    private let crossPlatformService = CrossPlatformLinkService.shared
    
    var body: some View {
        Group {
            if isLoading {
                // Loading state
                if compact {
                    ProgressView()
                        .scaleEffect(0.8)
                        .frame(width: 52, height: 52)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
                } else {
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
                }
            } else if let url = providerURL {
                // Button with URL
                Button(action: { openURL(url) }) {
                    if compact {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(colorScheme == .light ? Color.black : Color.white)
                            Image(systemName: platformName == "Spotify" ? "dot.radiowaves.left.and.right" : "applelogo")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(colorScheme == .light ? .white : .black)
                        }
                        .frame(width: 52, height: 52)
                    } else {
                        HStack(spacing: 12) {
                            // Platform-specific icon
                            Image(systemName: platformName == "Spotify" ? "dot.radiowaves.left.and.right" : "applelogo")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(colorScheme == .light ? .white : .black)
                            
                            Text("Open in \(platformName)")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(colorScheme == .light ? .white : .black)
                            
                            Spacer()
                            
                            Image(systemName: "arrow.up.forward.app")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor((colorScheme == .light ? Color.white : Color.black).opacity(0.9))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(colorScheme == .light ? Color.black : Color.white)
                        )
                    }
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                // Fallback placeholder so the slot always renders
                if compact {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(colorScheme == .light ? Color.black : Color.white)
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(colorScheme == .light ? .white : .black)
                    }
                    .frame(width: 52, height: 52)
                } else {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(colorScheme == .light ? .white : .black)
                        Text("Open in Music App")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(colorScheme == .light ? .white : .black)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(colorScheme == .light ? Color.black : Color.white)
                    )
                }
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
