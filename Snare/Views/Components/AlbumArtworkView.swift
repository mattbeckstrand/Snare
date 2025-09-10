import SwiftUI
import Kingfisher

struct AlbumArtworkView: View {
    let albumName: String
    let artistName: String
    let artworkUrl: String?
    let contentMode: SwiftUI.ContentMode
    @StateObject private var artworkLoader = AlbumArtworkLoader()
    
    init(albumName: String, artistName: String, artworkUrl: String? = nil, contentMode: SwiftUI.ContentMode = .fill) {
        self.albumName = albumName
        self.artistName = artistName
        self.artworkUrl = artworkUrl
        self.contentMode = contentMode
    }
    
    var body: some View {
        ZStack {
            if let image = artworkLoader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.1))
                    .overlay(
                        Group {
                            if artworkLoader.isLoading {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            }
                        }
                    )
            }
        }
        .onAppear {
            Task {
                await artworkLoader.loadArtwork(album: albumName, artist: artistName, artworkUrl: artworkUrl)
            }
        }
        .onChange(of: artworkUrl) { _ in
            Task {
                await artworkLoader.loadArtwork(album: albumName, artist: artistName, artworkUrl: artworkUrl)
            }
        }
    }
}

// MARK: - Album Artwork Loader
@MainActor
class AlbumArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false


    
    func loadArtwork(album: String, artist: String, artworkUrl: String?) async {
        // Reset state
        await MainActor.run {
            isLoading = false
        }
        
        // Priority 1: Check Kingfisher cache first (for both provided URL and album key)
        if let artworkUrl = artworkUrl, !artworkUrl.isEmpty {
            let cache = KingfisherManager.shared.cache
            let cacheResult = await withCheckedContinuation { continuation in
                cache.retrieveImage(forKey: artworkUrl) { result in
                    continuation.resume(returning: result)
                }
            }
            
            if case .success(let cacheResult) = cacheResult, let cached = cacheResult.image {
                await MainActor.run {
                    self.image = cached
                }
                return
            }
        }
        
        let cacheKey = "album:\(artist)-\(album)"
        let cache = KingfisherManager.shared.cache
        let cacheKeyResult = await withCheckedContinuation { continuation in
            cache.retrieveImage(forKey: cacheKey) { result in
                continuation.resume(returning: result)
            }
        }
        
        if case .success(let cacheResult) = cacheKeyResult, let cached = cacheResult.image {
            await MainActor.run {
                self.image = cached
            }
            return
        }
        
        // Priority 2: Try provided artwork URL from metadata
        if let artworkUrl = artworkUrl, !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
            await MainActor.run {
                self.loadFromURL(url,
                                cacheKey: cacheKey,
                                fallbackText: self.generateFallbackText(album: album, artist: artist),
                                album: album,
                                artist: artist,
                                attemptedDirect: true)
            }
            return
        }
        
        // Priority 3: Use aggressive search strategies
        await MainActor.run {
            isLoading = true
        }
        await performAggressiveAlbumSearch(album: album, artist: artist, cacheKey: cacheKey)
    }
    
    private func performAggressiveAlbumSearch(album: String, artist: String, cacheKey: String) async {
        // Strategy 1: Use AlbumArtworkService for lookup
        let serviceUrl = await AlbumArtworkService.shared.getArtworkUrl(album: album, artist: artist)
        if !serviceUrl.isEmpty, let url = URL(string: serviceUrl) {
            await MainActor.run {
                self.loadFromURL(url,
                                 cacheKey: cacheKey,
                                 fallbackText: self.generateFallbackText(album: album, artist: artist),
                                 album: album,
                                 artist: artist,
                                 attemptedDirect: false)
            }
            return
        }
        
        // Strategy 2: Try iTunes search with artist + album
        if !artist.isEmpty && !album.isEmpty {
            let searchTerm = "\(artist) \(album)"
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !itunesUrl.isEmpty, let url = URL(string: itunesUrl) {
                await MainActor.run {
                    self.loadFromURL(url,
                                     cacheKey: cacheKey,
                                     fallbackText: self.generateFallbackText(album: album, artist: artist),
                                     album: album,
                                     artist: artist,
                                     attemptedDirect: false)
                }
                return
            }
        }
        
        // Strategy 3: Try with just album name
        if !album.isEmpty {
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: album, entity: "album")
            if !itunesUrl.isEmpty, let url = URL(string: itunesUrl) {
                await MainActor.run {
                    self.loadFromURL(url,
                                     cacheKey: cacheKey,
                                     fallbackText: self.generateFallbackText(album: album, artist: artist),
                                     album: album,
                                     artist: artist,
                                     attemptedDirect: false)
                }
                return
            }
        }
        
        // Strategy 4: Try with just artist name
        if !artist.isEmpty {
            let itunesUrl = await ItunesArtworkService.shared.lookup(term: artist, entity: "album")
            if !itunesUrl.isEmpty, let url = URL(string: itunesUrl) {
                await MainActor.run {
                    self.loadFromURL(url,
                                     cacheKey: cacheKey,
                                     fallbackText: self.generateFallbackText(album: album, artist: artist),
                                     album: album,
                                     artist: artist,
                                     attemptedDirect: false)
                }
                return
            }
        }
        
        // If all strategies fail, generate local placeholder
        await MainActor.run {
            self.generateLocalPlaceholder(text: self.generateFallbackText(album: album, artist: artist))
        }
    }
    
    private func loadFromURL(_ url: URL,
                             cacheKey: String,
                             fallbackText: String,
                             album: String? = nil,
                             artist: String? = nil,
                             attemptedDirect: Bool = true) {
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                
                // Check if response is valid
                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode != 200 {
                    if attemptedDirect, let album = album, let artist = artist {
                        await performAggressiveAlbumSearch(album: album, artist: artist, cacheKey: cacheKey)
                    } else {
                        await generateLocalPlaceholder(text: fallbackText)
                    }
                    return
                }
                
                guard let image = UIImage(data: data) else {
                    if attemptedDirect, let album = album, let artist = artist {
                        await performAggressiveAlbumSearch(album: album, artist: artist, cacheKey: cacheKey)
                    } else {
                        await generateLocalPlaceholder(text: fallbackText)
                    }
                    return
                }
                
                await MainActor.run {
                    self.image = image
                    self.isLoading = false
                    // Cache the successfully loaded image in Kingfisher
                    KingfisherManager.shared.cache.store(image, forKey: cacheKey)
                    // Also cache with the URL for future direct lookups
                    KingfisherManager.shared.cache.store(image, forKey: url.absoluteString)
                }
                
            } catch {
                if attemptedDirect, let album = album, let artist = artist {
                    await performAggressiveAlbumSearch(album: album, artist: artist, cacheKey: cacheKey)
                } else {
                    await generateLocalPlaceholder(text: fallbackText)
                }
            }
        }
    }
    
    private func generateLocalPlaceholder(text: String) {
        self.image = createPlaceholderImage(text: text)
        self.isLoading = false
    }
    
    private func generateFallbackText(album: String, artist: String) -> String {
        let result: String
        if !album.isEmpty {
            result = String(album.prefix(2)).uppercased()
        } else if !artist.isEmpty {
            result = String(artist.prefix(2)).uppercased()
        } else {
            result = "♪"
        }
        return result
    }
    
    private func createPlaceholderImage(text: String) -> UIImage {
        let size = CGSize(width: 300, height: 300)
        let renderer = UIGraphicsImageRenderer(size: size)
        
        return renderer.image { context in
            // Background gradient
            let colors = [
                UIColor(red: 0.31, green: 0.27, blue: 0.90, alpha: 1.0), // Indigo
                UIColor(red: 0.49, green: 0.23, blue: 0.93, alpha: 1.0), // Purple
                UIColor(red: 0.86, green: 0.16, blue: 0.47, alpha: 1.0), // Pink
                UIColor(red: 0.86, green: 0.15, blue: 0.15, alpha: 1.0), // Red
                UIColor(red: 0.92, green: 0.35, blue: 0.05, alpha: 1.0), // Orange
                UIColor(red: 0.02, green: 0.59, blue: 0.41, alpha: 1.0), // Emerald
                UIColor(red: 0.03, green: 0.57, blue: 0.70, alpha: 1.0), // Cyan
                UIColor(red: 0.11, green: 0.31, blue: 0.85, alpha: 1.0)  // Blue
            ]
            
            let backgroundColor = colors.randomElement() ?? colors[0]
            backgroundColor.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            
            // Text
            let textColor = UIColor.white
            let font = UIFont.systemFont(ofSize: 80, weight: .bold)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor
            ]
            
            let textSize = text.size(withAttributes: attributes)
            let textRect = CGRect(
                x: (size.width - textSize.width) / 2,
                y: (size.height - textSize.height) / 2,
                width: textSize.width,
                height: textSize.height
            )
            
            text.draw(in: textRect, withAttributes: attributes)
        }
    }
} 