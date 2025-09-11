import SwiftUI

// MARK: - Album Cover Card
struct AlbumCoverCard: View {
    let album: Album

    var body: some View {
        VStack(spacing: 6) {
            AlbumArtworkView(albumName: album.title,
                             artistName: album.artist,
                             artworkUrl: album.artworkUrl,
                             contentMode: .fill)
                .frame(maxWidth: CGFloat.infinity)
                .aspectRatio(1, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.1), lineWidth: 0.5)
                )
                .debugSize("AlbumCoverCard.artwork")

            Text(album.title)
                .appTextStyle(.caption)
                .fontWeight(.semibold)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundColor(.primary)

            Text(album.artist)
                .appTextStyle(.footnote)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}

// MARK: - New Releases Section
struct NewReleasesSection: View {
    let albums: [Album] // Pass in at most 6 items for optimal layout

    // Callback when user taps "See All"
    var onSeeAll: (() -> Void)? = nil

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeaderView(title: "New Releases", onSeeAll: onSeeAll)

            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(albums.prefix(6)) { album in
                    NavigationLink(destination: AlbumDetailView(album: album)) {
                        AlbumCoverCard(album: album)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 20)
        }
        .background(AppColors.background)
    }
}

// MARK: - Preview
struct NewReleasesSection_Previews: PreviewProvider {
    static var previews: some View {
        // Mock six albums
        let mockAlbums: [Album] = (0..<6).map { i in
            Album(id: UUID(),
                  title: "Album \(i)",
                  artist: "Artist \(i)",
                  artworkUrl: "",
                  releaseDate: Date(),
                  totalTracks: nil,
                  genres: nil,
                  createdAt: Date(),
                  appleMusicId: nil,
                  spotifyId: nil,
                  previewUrl: nil,
                  externalUrls: nil)
        }
        NewReleasesSection(albums: mockAlbums)
            .previewLayout(.sizeThatFits)
    }
} 