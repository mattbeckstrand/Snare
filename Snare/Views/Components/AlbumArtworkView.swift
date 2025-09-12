import SwiftUI

/// Legacy shim for existing callsites. Delegates to the unified ArtworkView.
struct AlbumArtworkView: View {
    let albumName: String
    let artistName: String
    var artworkUrl: String? = nil
    var contentMode: ContentMode = .fill

    var body: some View {
        ArtworkView(item: .album(name: albumName, artist: artistName, url: artworkUrl))
            .aspectRatio(contentMode: contentMode)
    }
}


