import SwiftUI

/// Reusable component for "Open in Provider" buttons that uses cross-platform linking
struct OpenInProviderButtonView: View {
    let song: Song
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
            } else {
                // Debug: Show current state when neither loading nor URL available
                Text("🔍 DEBUG: isLoading=\(isLoading), hasURL=\(providerURL != nil), platform=\(platformName)")
                    .font(.caption)
                    .padding()
                    .background(Color.orange)
                    .foregroundColor(.white)
                    .cornerRadius(8)
            }
        }
        .task {
            print("🔍 TASK: Starting loadCrossPlatformLink for \(song.title)")
            await loadCrossPlatformLink()
            print("🔍 TASK: Completed loadCrossPlatformLink - hasURL: \(providerURL != nil)")
        }
    }
    
    private func loadCrossPlatformLink() async {
        isLoading = true
        
        print("🔍 REGION = \(Locale.current.region?.identifier.lowercased() ?? "unknown")")
        let result = await crossPlatformService.getSongLink(for: song)
        print("🔍 Chosen link (\(result.platformName)): \(result.url?.absoluteString ?? "nil")")
        
        await MainActor.run {
            self.providerURL = result.url
            self.platformName = result.platformName
            self.isLoading = false
        }
    }
}

#Preview {
    let sampleSong = Song(
        id: UUID(),
        title: "Sample Song",
        artist: "Sample Artist",
        album: "Sample Album",
        albumArtUrl: "",
        duration: 180.0,
        genre: "Pop",
        releaseDate: Date(),
        createdAt: Date(),
        spotifyId: "sample_spotify_id",
        appleMusicId: nil,
        previewUrl: nil,
        externalUrls: nil,
        playedAt: nil,
        isrc: nil
    )
    
    OpenInProviderButtonView(song: sampleSong)
        .padding()
}