import SwiftUI

struct AlbumArtworkView: View {
    let albumName: String
    let artistName: String
    let artworkUrl: String?
    @StateObject private var artworkLoader = AlbumArtworkLoader()
    
    init(albumName: String, artistName: String, artworkUrl: String? = nil) {
        self.albumName = albumName
        self.artistName = artistName
        self.artworkUrl = artworkUrl
    }
    
    var body: some View {
        ZStack {
            if let image = artworkLoader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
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
            artworkLoader.loadArtwork(album: albumName, artist: artistName, artworkUrl: artworkUrl)
        }
        .onChange(of: artworkUrl) { _ in
            artworkLoader.loadArtwork(album: albumName, artist: artistName, artworkUrl: artworkUrl)
        }
    }
}

// MARK: - Album Artwork Loader
@MainActor
class AlbumArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false
    
    func loadArtwork(album: String, artist: String, artworkUrl: String?) {
        // Reset state
        isLoading = false
        
        // Priority 1: Check cache first (for both provided URL and album key)
        if let artworkUrl = artworkUrl, !artworkUrl.isEmpty {
            if let cached = ImageCacheService.shared.getImage(from: artworkUrl) {
                self.image = cached
                return
            }
        }
        
        let cacheKey = "album:\(artist)-\(album)"
        if let cached = ImageCacheService.shared.getImage(from: cacheKey) {
            self.image = cached
            return
        }
        
        // Priority 2: Try provided artwork URL from metadata
        if let artworkUrl = artworkUrl, !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
            loadFromURL(url, cacheKey: cacheKey, fallbackText: generateFallbackText(album: album, artist: artist))
            return
        }
        
        // Priority 3: Use AlbumArtworkService for lookup
        isLoading = true
        Task {
            let serviceUrl = await AlbumArtworkService.shared.getArtworkUrl(album: album, artist: artist)
            if !serviceUrl.isEmpty, let url = URL(string: serviceUrl) {
                await MainActor.run {
                    self.loadFromURL(url, cacheKey: cacheKey, fallbackText: self.generateFallbackText(album: album, artist: artist))
                }
            } else {
                // FIX: Call non-async version directly
                self.generateLocalPlaceholder(text: self.generateFallbackText(album: album, artist: artist))
            }
        }
    }
    
    private func loadFromURL(_ url: URL, cacheKey: String, fallbackText: String) {
        isLoading = true
        
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                
                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode != 200 {
                    generateLocalPlaceholder(text: fallbackText)
                    return
                }
                
                guard let image = UIImage(data: data) else {
                    generateLocalPlaceholder(text: fallbackText)
                    return
                }
                
                await MainActor.run {
                    self.image = image
                    self.isLoading = false
                    ImageCacheService.shared.cacheImage(image, for: cacheKey)
                    ImageCacheService.shared.cacheImage(image, for: url.absoluteString)
                }
                
            } catch {
                generateLocalPlaceholder(text: fallbackText)
            }
        }
    }
    
    private func generateLocalPlaceholder(text: String) {
        self.image = createPlaceholderImage(text: text)
        self.isLoading = false
    }
    
    private func generateFallbackText(album: String, artist: String) -> String {
        if !album.isEmpty {
            return String(album.prefix(2)).uppercased()
        } else if !artist.isEmpty {
            return String(artist.prefix(2)).uppercased()
        } else {
            return "AL"
        }
    }
    
    private func createPlaceholderImage(text: String) -> UIImage {
        let size = CGSize(width: 300, height: 300)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            UIColor.gray.withAlphaComponent(0.2).setFill()
            ctx.fill(rect)
            
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 120, weight: .bold),
                .foregroundColor: UIColor.gray
            ]
            let attributedText = NSAttributedString(string: text, attributes: attributes)
            let textSize = attributedText.size()
            attributedText.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2))
        }
    }
} 