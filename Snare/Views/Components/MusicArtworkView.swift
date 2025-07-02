import SwiftUI
import MusicKit

struct MusicArtworkView: View {
    let artworkURL: String
    let appleMusicId: String?
    let spotifyId: String?
    // Optional debug context for easier tracing in development builds
    #if DEBUG
    let debugTitle: String?
    let debugArtist: String?
    #endif
    
    @State private var image: UIImage?
    @State private var artwork: Artwork?
    @State private var isLoading = true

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
            if let artwork = artwork {
                ArtworkImage(artwork, width: 300, height: 300)
                    .aspectRatio(contentMode: .fill)
            } else if let image = image {
                Image(uiImage: image)
                    .resizable()
            } else {
                Rectangle()
                    .fill(Color(.systemGray6))
                
                if isLoading {
                    ProgressView()
                } else {
                    Image(systemName: "music.note")
                        .foregroundColor(.secondary)
                        .font(.largeTitle)
                }
            }
        }
        .onAppear(perform: load)
        .onChange(of: artworkURL) { _ in
            load()
        }
    }
    
    private func load() {
        self.image = nil
        self.artwork = nil
        self.isLoading = true
        
#if DEBUG
        print("🎨 [MusicArtworkView] Starting load. artworkURL: \(artworkURL.prefix(80)), spotifyId: \(spotifyId ?? "nil"), appleMusicId: \(appleMusicId ?? "nil")")
        if artworkURL.hasPrefix("musicKit://") {
            print("🚨 [MusicArtworkView] CRITICAL: Received musicKit URL! '\(artworkURL)'")
        }
        if artworkURL.isEmpty {
            print("🔍 [MusicArtworkView] Received empty URL - will try service ID fallbacks")
        }
#endif
        
        Task {
            // Treat MusicKit scheme URLs as "no URL" so we can try service ID fallbacks
            let isMusicKitScheme = artworkURL.hasPrefix("musicKit://")
            let hasHTTPArtwork = !artworkURL.isEmpty && !isMusicKitScheme

            if hasHTTPArtwork {
                if let cachedImage = ImageCacheService.shared.getImage(from: artworkURL) {
#if DEBUG
                    print("🎨 [MusicArtworkView] Cache hit for URL")
#endif
                    self.image = cachedImage
                    self.isLoading = false
                    return
                }

                do {
#if DEBUG
                    print("🎨 [MusicArtworkView] Cache miss – requesting network load")
#endif
                    self.image = try await ImageCacheService.shared.loadImage(from: artworkURL)
                    self.isLoading = false
                    return
                } catch {
#if DEBUG
                    print("🛑 [MusicArtworkView] Failed to load URL – \(error.localizedDescription)")
#endif
                    // fallthrough to service ID fallbacks
                }
            } else if isMusicKitScheme {
#if DEBUG
                print("🚨 [MusicArtworkView] Skipping musicKit URL, going straight to service ID fallbacks")
#endif
            }

            // Try Spotify first (more reliable cross-user URLs)
            if let spotifyId = spotifyId {
#if DEBUG
                print("🎨 [MusicArtworkView] Attempting Spotify fallback for id: \(spotifyId)")
#endif
                do {
                    // Get track info to extract album artwork
                    let trackInfo = try await SpotifyService.shared.getTrack(id: spotifyId)
                    if let albumArtwork = trackInfo.album.images.first?.url {
                        self.image = try await ImageCacheService.shared.loadImage(from: albumArtwork)
                        self.isLoading = false
                        return
                    }
                } catch {
#if DEBUG
                    print("🛑 [MusicArtworkView] Spotify fallback failed – \(error.localizedDescription)")
#endif
                }
            }

            // Try Apple Music as final fallback
            if let appleMusicId = appleMusicId {
#if DEBUG
                print("🎨 [MusicArtworkView] Attempting Apple Music fallback for id: \(appleMusicId)")
#endif
                do {
                    if let librarySong = try await AppleMusicService.shared.getLibrarySong(id: appleMusicId) {
                        self.artwork = librarySong.artwork
#if DEBUG
                        if self.artwork == nil {
                            print("🛑 [MusicArtworkView] Apple Music librarySong returned but artwork is nil for id: \(appleMusicId)")
                        }
#endif
                    } else {
#if DEBUG
                        print("🛑 [MusicArtworkView] Apple Music librarySong not found for id: \(appleMusicId)")
#endif
                    }
                    self.isLoading = false
                } catch {
#if DEBUG
                    print("🛑 [MusicArtworkView] Error fetching Apple Music song – \(error.localizedDescription)")
#endif
                    self.isLoading = false
                }
            } else {
#if DEBUG
                print("🛑 [MusicArtworkView] No service IDs available for song: \(debugTitle ?? "<unknown>") by \(debugArtist ?? "<unknown>")")
#endif
                self.isLoading = false
            }
        }
    }
} 