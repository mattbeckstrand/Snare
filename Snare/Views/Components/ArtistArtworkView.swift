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
        
        #if DEBUG
        print("🎨 [ArtistArtworkLoader] Loading artwork for: \(artistName) – providedURL='\(artworkUrl ?? "nil")'")
        #endif
        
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
        
        // Priority 3: Use ArtistArtworkService for lookup
        isLoading = true
        Task {
            let serviceUrl = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
            if !serviceUrl.isEmpty, let url = URL(string: serviceUrl) {
                await MainActor.run {
                    self.loadFromURL(url, cacheKey: cacheKey, fallbackText: self.generateFallbackText(for: artistName))
                }
            } else {
                await MainActor.run {
                    self.generateLocalPlaceholder(text: self.generateFallbackText(for: artistName))
                }
            }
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
                
                guard let image = UIImage(data: data) else {
                    await generateLocalPlaceholder(text: fallbackText)
                    return
                }
                
                await MainActor.run {
                    self.image = image
                    self.isLoading = false
                    // Cache the successfully loaded image
                    ImageCacheService.shared.cacheImage(image, for: cacheKey)
                    // Also cache with the URL for future direct lookups
                    ImageCacheService.shared.cacheImage(image, for: url.absoluteString)
                }
                
            } catch {
                await generateLocalPlaceholder(text: fallbackText)
            }
        }
    }
    
    private func generateLocalPlaceholder(text: String) async {
        await MainActor.run {
            self.image = createPlaceholderImage(text: text)
            self.isLoading = false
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
        let colors = ["4f46e5", "7c3aed", "db2777", "dc2626", "ea580c", "059669", "0891b2", "1d4ed8"]
        let colorIndex = abs(text.hashValue) % colors.count
        let colorHex = colors[colorIndex]
        
        // Convert hex to UIColor
        let backgroundColor = UIColor(hexString: colorHex) ?? UIColor.systemBlue
        
        return UIGraphicsImageRenderer(size: size).image { context in
            // Fill background
            backgroundColor.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            
            // Draw text
            let font = UIFont.systemFont(ofSize: 48, weight: .bold)
            let textColor = UIColor.white
            let textRect = CGRect(x: 0, y: size.height/2 - 30, width: size.width, height: 60)
            
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = .center
            
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
                .paragraphStyle: paragraphStyle
            ]
            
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