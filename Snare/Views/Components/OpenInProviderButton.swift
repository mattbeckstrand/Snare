import SwiftUI

/// The type of content to open in the user's preferred music provider.
enum OpenInProviderContent {
    case song(Song)
    case album(Album)
    case artist(name: String)
}

/// Unified "Open in Provider" button that replaces OpenInProviderButtonView,
/// OpenInProviderAlbumButtonView, and OpenInProviderArtistButtonView.
struct OpenInProviderButton: View {
    let content: OpenInProviderContent
    var compact: Bool = false
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var providerURL: URL?
    @State private var platformName: String = "Music App"
    @State private var isLoading = false

    private let crossPlatformService = CrossPlatformLinkService.shared

    /// Artist uses a gray background style; song/album use black/white.
    private var isArtistStyle: Bool {
        if case .artist = content { return true }
        return false
    }

    var body: some View {
        Group {
            if isLoading {
                loadingView
            } else if let url = providerURL {
                linkButton(url: url)
            } else if !isArtistStyle {
                // Song/Album show a fallback placeholder; artist hides when no URL
                fallbackView
            }
        }
        .task {
            await resolveLink()
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private var loadingView: some View {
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
    }

    @ViewBuilder
    private func linkButton(url: URL) -> some View {
        Button(action: { openURL(url) }) {
            if compact {
                compactButtonLabel
            } else if isArtistStyle {
                artistButtonLabel
            } else {
                standardButtonLabel
            }
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var compactButtonLabel: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(colorScheme == .light ? Color.black : Color.white)
            platformIcon(size: 18)
                .foregroundColor(colorScheme == .light ? .white : .black)
        }
        .frame(width: 52, height: 52)
    }

    private var standardButtonLabel: some View {
        HStack(spacing: 12) {
            platformIcon(size: 16)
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

    private var artistButtonLabel: some View {
        HStack(spacing: 12) {
            platformIcon(size: 16)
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

    @ViewBuilder
    private var fallbackView: some View {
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

    private func platformIcon(size: CGFloat) -> some View {
        Image(systemName: platformName == "Spotify" ? "dot.radiowaves.left.and.right" : "applelogo")
            .font(.system(size: size, weight: .semibold))
    }

    // MARK: - Link Resolution

    private func resolveLink() async {
        isLoading = true
        switch content {
        case .song(let song):
            let result = await crossPlatformService.getSongLink(for: song)
            await MainActor.run {
                self.providerURL = result.url
                self.platformName = result.platformName
            }
        case .album(let album):
            let result = await crossPlatformService.getAlbumLink(for: album)
            await MainActor.run {
                self.providerURL = result.url
                self.platformName = result.platformName
            }
        case .artist(let name):
            let platform = await getPreferredPlatform()
            let platformLabel = platform == .spotify ? "Spotify" : "Apple Music"
            let url = buildArtistSearchURL(for: name, on: platform)
            await MainActor.run {
                self.providerURL = url
                self.platformName = platformLabel
            }
        }
        await MainActor.run { self.isLoading = false }
    }

    private func getPreferredPlatform() async -> MusicServiceManager.MusicPlatform {
        do {
            if let platform = try await ProfileService.shared.getPrimaryMusicPlatform() {
                return platform.name.lowercased() == "spotify" ? .spotify : .appleMusic
            }
        } catch {
            print("[OpenInProviderButton] Failed to get preferred platform: \(error)")
        }
        let manager = MusicServiceManager.shared
        if manager.isConnected(to: .spotify) { return .spotify }
        if manager.isConnected(to: .appleMusic) { return .appleMusic }
        return .spotify
    }

    private func buildArtistSearchURL(for artistName: String, on platform: MusicServiceManager.MusicPlatform) -> URL? {
        let encoded = artistName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? artistName
        switch platform {
        case .spotify:
            return URL(string: "https://open.spotify.com/search/\(encoded)")
        case .appleMusic:
            return URL(string: "https://music.apple.com/search?term=\(encoded)")
        }
    }
}
