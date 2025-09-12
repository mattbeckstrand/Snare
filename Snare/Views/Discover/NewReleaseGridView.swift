import SwiftUI

struct NewRelease: Identifiable {
    let id = UUID()
    let album: Album
    let source: MusicPlatform
    let releaseDate: Date
}

struct NewReleaseGridView: View {
    let releases: [NewRelease]
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(releases) { rel in
                    NavigationLink(destination: AlbumDetailView(album: rel.album)) {
                        ArtworkView(item: .album(name: rel.album.title, artist: rel.album.artist, url: rel.album.artworkUrl))
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: CGFloat.infinity)
                            .aspectRatio(1, contentMode: .fill)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.secondary.opacity(0.1), lineWidth: 0.5)
                            )
                            .debugSize("NewReleaseGridView.tile")
                    }
                }
            }
            .padding()
        }
        .navigationTitle("New Releases")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
    }
}

struct NewReleaseGridView_Previews: PreviewProvider {
    static var previews: some View {
        let mockAlbums: [Album] = (0..<10).map { i in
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
        let rels = mockAlbums.map { NewRelease(album: $0, source: .appleMusic, releaseDate: Date()) }
        NavigationView {
            NewReleaseGridView(releases: rels)
        }
    }
} 