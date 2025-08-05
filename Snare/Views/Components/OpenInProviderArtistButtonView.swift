import SwiftUI

/// Reusable component for "Open in Provider" buttons for artists that uses user's preferred platform
struct OpenInProviderArtistButtonView: View {
    let artistName: String
    @Environment(\.openURL) private var openURL
    @State private var providerURL: URL?
    @State private var platformName: String = "Music App"
    @State private var isLoading = false
    
    private let profileService = ProfileService.shared
    private let musicServiceManager = MusicServiceManager.shared
    
    var body: some View {
        Group {
            if isLoading {
                // Loading state
                HStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(0.8)
                    
                    Text("Getting link...")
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
            await loadPreferredPlatformLink()
        }
    }
    
    private func loadPreferredPlatformLink() async {
        isLoading = true
        
        let preferredPlatform = await getUserPreferredPlatform()
        let preferredPlatformName = preferredPlatform == .spotify ? "Spotify" : "Apple Music"
        
        let result = getArtistURL(for: artistName, on: preferredPlatform)
        
        await MainActor.run {
            self.providerURL = result
            self.platformName = preferredPlatformName
            self.isLoading = false
        }
    }
    
    private func getUserPreferredPlatform() async -> MusicServiceManager.MusicPlatform {
        do {
            if let platform = try await profileService.getPrimaryMusicPlatform() {
                return platform.name.lowercased() == "spotify" ? .spotify : .appleMusic
            }
        } catch {
            print("Failed to get user's preferred platform: \(error)")
        }
        
        // Fallback: prefer the platform they're currently connected to
        if musicServiceManager.isConnected(to: .spotify) {
            return .spotify
        } else if musicServiceManager.isConnected(to: .appleMusic) {
            return .appleMusic
        }
        
        // Default fallback
        return .spotify
    }
    
    private func getArtistURL(for artistName: String, on platform: MusicServiceManager.MusicPlatform) -> URL? {
        let encodedArtist = artistName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? artistName
        
        switch platform {
        case .spotify:
            return URL(string: "https://open.spotify.com/search/\(encodedArtist)")
        case .appleMusic:
            return URL(string: "https://music.apple.com/search?term=\(encodedArtist)")
        }
    }
}

#Preview {
    OpenInProviderArtistButtonView(artistName: "Taylor Swift")
        .padding()
}