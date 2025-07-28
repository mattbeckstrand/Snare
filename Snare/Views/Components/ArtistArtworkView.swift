import SwiftUI

struct ArtistArtworkView: View {
    let artistName: String
    let artworkUrl: String?
    @StateObject private var artworkLoader = ArtistArtworkLoader()
    
    // Primary initializer - with artwork URL from metadata
    init(artistName: String, artworkUrl: String? = nil) {
        self.artistName = artistName
        self.artworkUrl = artworkUrl
    }
    
    // Legacy initializer for backward compatibility
    init(artistName: String) {
        self.artistName = artistName
        self.artworkUrl = nil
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
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            }
                        }
                    )
            }
        }
        .onAppear {
            artworkLoader.loadArtwork(for: artistName, artworkUrl: artworkUrl)
        }
        .onChange(of: artworkUrl) { _ in
            artworkLoader.loadArtwork(for: artistName, artworkUrl: artworkUrl)
        }
    }
}

// MARK: - Artist Artwork Loader
@MainActor
class ArtistArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false
    
    func loadArtwork(for artistName: String, artworkUrl: String?) {
        // Reset state
        isLoading = false
        
        // Priority 1: Check cache first (for both provided URL and artist name)
        if let artworkUrl = artworkUrl, !artworkUrl.isEmpty {
            if let cached = ImageCacheService.shared.getImage(from: artworkUrl) {
                self.image = cached
                return
            }
        }
        
        // Also check cache for artist name-based lookup
        let cacheKey = "artist:\(artistName)"
        if let cached = ImageCacheService.shared.getImage(from: cacheKey) {
            self.image = cached
            return
        }
        
        // Priority 2: Try provided artwork URL from metadata
        if let artworkUrl = artworkUrl, !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
            loadFromURL(url, cacheKey: artworkUrl, fallbackText: generateFallbackText(for: artistName))
            return
        }
        
        // Priority 3: Use aggressive search strategies
        isLoading = true
        Task {
            await performAggressiveArtistSearch(for: artistName, cacheKey: cacheKey)
        }
    }
    
    private func performAggressiveArtistSearch(for artistName: String, cacheKey: String) async {
        // Strategy 1: Use ArtistArtworkService for lookup
        let serviceUrl = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
        if !serviceUrl.isEmpty, let url = URL(string: serviceUrl) {
            await MainActor.run {
                self.loadFromURL(url, cacheKey: cacheKey, fallbackText: self.generateFallbackText(for: artistName))
            }
            return
        }
        
        // Strategy 2: Try iTunes search for artist
        let itunesUrl = await ItunesArtworkService.shared.lookup(term: artistName, entity: "album")
        if !itunesUrl.isEmpty, let url = URL(string: itunesUrl) {
            await MainActor.run {
                self.loadFromURL(url, cacheKey: cacheKey, fallbackText: self.generateFallbackText(for: artistName))
            }
            return
        }
        
        // Strategy 3: Try with "artist" entity specifically
        let artistUrl = await ItunesArtworkService.shared.lookup(term: artistName, entity: "artist")
        if !artistUrl.isEmpty, let url = URL(string: artistUrl) {
            await MainActor.run {
                self.loadFromURL(url, cacheKey: cacheKey, fallbackText: self.generateFallbackText(for: artistName))
            }
            return
        }
        
        // If all strategies fail, generate local placeholder
        await MainActor.run {
            self.generateLocalPlaceholder(text: self.generateFallbackText(for: artistName))
        }
    }
    
    private func loadFromURL(_ url: URL, cacheKey: String, fallbackText: String) {
        isLoading = true
        
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                
                // Check if response is valid
                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode != 200 {
                    await generateLocalPlaceholder(text: fallbackText)
                    return
                }
                
                guard let rawImage = UIImage(data: data) else {
                    await generateLocalPlaceholder(text: fallbackText)
                    return
                }
                // Ensure the bitmap is a square (centre-crop if needed)
                let image = rawImage.croppedToSquare()

                await MainActor.run {
                    self.image = image
                    self.isLoading = false
                    // Cache the successfully loaded (square) image
                    ImageCacheService.shared.cacheImage(image, for: cacheKey)
                    // Also cache with the URL for future direct lookups
                    ImageCacheService.shared.cacheImage(image, for: url.absoluteString)
                }
                
            } catch {
                await generateLocalPlaceholder(text: fallbackText)
            }
        }
    }
    
    private func generateLocalPlaceholder(text: String) {
        self.image = createPlaceholderImage(text: text)
        self.isLoading = false
    }
    
    private func generateFallbackText(for artistName: String) -> String {
        if !artistName.isEmpty {
            return String(artistName.prefix(2)).uppercased()
        } else {
            return "♪"
        }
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

// MARK: - UIColor Hex Extension
extension UIColor {
    convenience init?(hexString: String) {
        let hex = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            return nil
        }
        self.init(
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            alpha: Double(a) / 255
        )
    }
} 

// MARK: - UIImage helper
private extension UIImage {
    /// Returns a centred square crop of the image (no-op if already square)
    func croppedToSquare() -> UIImage {
        if size.width == size.height { return self }

        let side = min(size.width, size.height)
        let originX = (size.width - side) / 2
        let originY = (size.height - side) / 2
        let rect = CGRect(x: originX * scale,
                          y: originY * scale,
                          width: side * scale,
                          height: side * scale)
        guard let cg = cgImage?.cropping(to: rect) else { return self }
        return UIImage(cgImage: cg, scale: scale, orientation: imageOrientation)
    }
} 