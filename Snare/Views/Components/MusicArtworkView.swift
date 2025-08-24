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
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .onAppear {
                            print("[MusicArtworkView] render image size=\(image.size) container=\(geo.size) title='\(song.title)' artist='\(song.artist)'")
                        }
                }
            } else {
                // Enhanced fallback with better visual design
                GeometryReader { geo in
                    Rectangle()
                        .fill(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    Color(.systemGray6),
                                    Color(.systemGray5)
                                ]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Group {
                                if artworkLoader.isLoading {
                                    VStack(spacing: 8) {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                            .progressViewStyle(CircularProgressViewStyle(tint: .gray))
                                        Text("Loading...")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                } else {
                                    VStack(spacing: 4) {
                                        Image(systemName: "music.note")
                                            .foregroundColor(.secondary)
                                            .font(.title2)
                                        Text(generateFallbackText())
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        )
                        .onAppear {
                            print("[MusicArtworkView] render placeholder container=\(geo.size) title='\(song.title)' artist='\(song.artist)' loading=\(artworkLoader.isLoading)")
                        }
                }
            }
        }
        .onAppear {
            Task {
                await artworkLoader.loadArtwork(for: song)
            }
        }
        .onChange(of: song.albumArtUrl) { _ in
            Task {
                await artworkLoader.loadArtwork(for: song)
            }
        }
        .onChange(of: song.title) { _ in
            Task {
                await artworkLoader.loadArtwork(for: song)
            }
        }
        .onChange(of: song.artist) { _ in
            Task {
                await artworkLoader.loadArtwork(for: song)
            }
        }
        .onChange(of: song.album) { _ in
            Task {
                await artworkLoader.loadArtwork(for: song)
            }
        }
    }
    
    private func generateFallbackText() -> String {
        if !song.album.isEmpty {
            return String(song.album.prefix(8)).uppercased()
        } else if !song.title.isEmpty {
            return String(song.title.prefix(8)).uppercased()
        } else if !song.artist.isEmpty {
            return String(song.artist.prefix(8)).uppercased()
        } else {
            return "MUSIC"
        }
    }
} 