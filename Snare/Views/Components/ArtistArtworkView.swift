import SwiftUI

/// Legacy shim for existing callsites. Delegates to the unified ArtworkView.
struct ArtistArtworkView: View {
    let artistName: String
    var artworkUrl: String? = nil

    var body: some View {
        ArtworkView(item: .artist(name: artistName, url: artworkUrl))
    }
}


