import SwiftUI
import MusicKit

struct MusicArtworkView: View {
    let song: Song
    @StateObject private var artworkLoader = ArtworkLoader()

    // Preferred initializer - use Song object directly
    init(song: Song) {
        self.song = song
    }
    
    // Legacy support for existing usage without spotifyId
    init(artworkURL: String, appleMusicId: String?, debugTitle: String? = nil, debugArtist: String? = nil) {
        // Create a minimal song object for the new system
        self.song = Song(
            id: UUID(),
            title: debugTitle ?? "",
            artist: debugArtist ?? "",
            album: "", // Will use title for fallback
            albumArtUrl: artworkURL,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: Date(),
            spotifyId: nil,
            appleMusicId: appleMusicId,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
    }

    // Full legacy support with all parameters including spotifyId
    init(artworkURL: String, appleMusicId: String? = nil, spotifyId: String? = nil, debugTitle: String? = nil, debugArtist: String? = nil) {
        // Create a minimal song object for the new system
        self.song = Song(
            id: UUID(),
            title: debugTitle ?? "",
            artist: debugArtist ?? "",
            album: "", // Will use title for fallback
            albumArtUrl: artworkURL,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: Date(),
            spotifyId: spotifyId,
            appleMusicId: appleMusicId,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
    }

    var body: some View {
        ZStack {
            if let image = artworkLoader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(Color(.systemGray6))
                
                if artworkLoader.isLoading {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: "music.note")
                        .foregroundColor(.secondary)
                        .font(.largeTitle)
                }
            }
        }
        .onAppear {
            artworkLoader.loadArtwork(for: song)
        }
        .onChange(of: song.albumArtUrl) { _ in
            artworkLoader.loadArtwork(for: song)
        }
    }
} 