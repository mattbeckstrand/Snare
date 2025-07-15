import SwiftUI

/// Card for discovery shares in feed – emphasises artwork with a discovery pill and user overlay.
struct FeedDiscoveryCard: View {
    let discovery: Discovery
    let profile: Profile?
    var onUserTapped: (() -> Void)? = nil
    var onCardTapped: (() -> Void)? = nil

    // MARK: - Helpers
    private var song: Song? { discovery.toSong() }
    private var username: String { profile?.displayName ?? profile?.username ?? "Unknown" }
    private var title: String { song?.title ?? discovery.title ?? "Unknown" }

    // MARK: - Body
    var body: some View {
        Button(action: { onCardTapped?() }) {
            VStack(alignment: .leading, spacing: 8) {
                // Artwork (uses shared MusicArtworkView for consistent loading)
                ZStack(alignment: .topLeading) {
                    if let song = song {
                        MusicArtworkView(song: song)
                            .aspectRatio(1, contentMode: .fill)
                    } else {
                        Color(.secondarySystemBackground)
                            .aspectRatio(1, contentMode: .fill)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(discoveryPill, alignment: .topLeading)

                // Username & song title
                VStack(alignment: .leading, spacing: 2) {
                    Text(username)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text(title)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)
            }
            .padding(12)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 4)
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - Subviews
    private var discoveryPill: some View {
        Text("DISCOVERY")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                LinearGradient(
                    colors: [Color.purple, Color.indigo],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(Capsule())
            .padding(6)
    }
} 