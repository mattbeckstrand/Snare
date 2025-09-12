import SwiftUI

/// Legacy shim for existing callsites. Delegates to the unified ArtworkView.
struct MusicArtworkView: View {
    let song: Song

    var body: some View {
        ArtworkView(item: .song(song))
    }
}


