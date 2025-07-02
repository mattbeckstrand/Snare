import SwiftUI
import MusicKit

struct MusicArtworkView: View {
    let song: Song
    @StateObject private var artworkLoader = ArtworkLoader()

    
    // Legacy support for existing usage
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
            playedAt: nil
        )
    }
    
    // New preferred initializer
    init(song: Song) {
        self.song = song
    }

    // Primary initializer with all parameters
    init(artworkURL: String, appleMusicId: String? = nil, spotifyId: String? = nil, debugTitle: String? = nil, debugArtist: String? = nil) {
        self.artworkURL = artworkURL
        self.appleMusicId = appleMusicId
        self.spotifyId = spotifyId
        #if DEBUG
        self.debugTitle = debugTitle
        self.debugArtist = debugArtist
        #endif
    }
    
    // Convenience initializer from Song object
    init(song: Song) {
        self.artworkURL = song.albumArtUrl
        self.appleMusicId = song.appleMusicId
        self.spotifyId = song.spotifyId
        #if DEBUG
        self.debugTitle = song.title
        self.debugArtist = song.artist
        #endif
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