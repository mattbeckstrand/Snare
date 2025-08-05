import SwiftUI
import Kingfisher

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
            Task {
                await artworkLoader.loadArtwork(for: artistName, artworkUrl: artworkUrl)
            }
        }
        .onChange(of: artworkUrl) { _ in
            Task {
                await artworkLoader.loadArtwork(for: artistName, artworkUrl: artworkUrl)
            }
        }
    }
}

// MARK: - Artist Artwork Loader
@MainActor
class ArtistArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false
    
    func loadArtwork(for artistName: String, artworkUrl: String?) async {
        // Reset state
        await MainActor.run {
            isLoading = false
        }
        
        // Priority 1: Check Kingfisher cache first (for both provided URL and artist name)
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
        
        // Also check cache for artist name-based lookup
        let cacheKey = "artist:\(artistName)"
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
                self.loadFromURL(url, cacheKey: artworkUrl, fallbackText: self.generateFallbackText(for: artistName))
            }
            return
        }
        
        // Priority 3: Use aggressive search strategies
        await MainActor.run {
            isLoading = true
        }
        await performAggressiveArtistSearch(for: artistName, cacheKey: cacheKey)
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
        
        // Handle inline SVG placeholders without a network fetch
        if url.absoluteString.hasPrefix("data:image/svg+xml;base64,") {
            Task {
                do {
                    let image = try await withCheckedThrowingContinuation { continuation in
                        KingfisherManager.shared.retrieveImage(with: url) { result in
                            continuation.resume(with: result.map { $0.image })
                        }
                    }
                    await MainActor.run {
                        self.image = image
                        self.isLoading = false
                        // Cache under artist key as well in Kingfisher
                        KingfisherManager.shared.cache.store(image, forKey: cacheKey)
                    }
                } catch {
                    await MainActor.run {
                        self.generateLocalPlaceholder(text: fallbackText)
                    }
                }
            }
            return
        }
        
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
                #if DEBUG
                #endif

                // 1️⃣ Remove transparent border
                let step1 = rawImage.trimmedTransparentBorders()
                #if DEBUG
                if step1.size != rawImage.size {
                } else {
                }
                #endif

                // 2️⃣ Remove solid-colour padding rows/columns (common in logo images)
                let step2 = step1.trimmedUniformColorBorders()
                #if DEBUG
                if step2.size != step1.size {
                } else {
                }
                #endif

                // 3️⃣ Centre-crop to square
                let image = step2.croppedToSquare()
                #if DEBUG
                #endif

                await MainActor.run {
                    self.image = image
                    self.isLoading = false
                    // Cache the successfully loaded (square) image in Kingfisher
                    KingfisherManager.shared.cache.store(image, forKey: cacheKey)
                    // Also cache with the URL for future direct lookups
                    KingfisherManager.shared.cache.store(image, forKey: url.absoluteString)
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

    /// Trims fully-transparent rows/columns from the image edges (no-op if no alpha channel or no transparent border).
    func trimmedTransparentBorders(alphaThreshold: UInt8 = 5) -> UIImage {
        guard let cg = self.cgImage else { return self }
        let alphaInfo = cg.alphaInfo
        // Skip if image has no alpha channel
        if alphaInfo == .none || alphaInfo == .noneSkipFirst || alphaInfo == .noneSkipLast {
            return self
        }

        let width = cg.width
        let height = cg.height
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width

        guard let dataProvider = cg.dataProvider,
              let data = dataProvider.data,
              let ptr = CFDataGetBytePtr(data) else { return self }

        var minX = width
        var minY = height
        var maxX = 0
        var maxY = 0

        for y in 0..<height {
            for x in 0..<width {
                let index = y * bytesPerRow + x * bytesPerPixel
                let alpha = ptr[index + 3]
                if alpha > alphaThreshold {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }

        // If no non-transparent pixel found, return self
        if maxX < minX || maxY < minY { return self }

        // Already no transparent border
        if minX == 0 && minY == 0 && maxX == width - 1 && maxY == height - 1 {
            return self
        }

        let rect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard let cropped = cg.cropping(to: rect) else { return self }
        return UIImage(cgImage: cropped, scale: scale, orientation: imageOrientation)
    }

    /// Trims continuous rows/columns from each edge where all pixels are within a colour tolerance of the edge pixel (handles solid-colour padding).
    func trimmedUniformColorBorders(colorTolerance: Int = 10, sampleStride: Int = 4) -> UIImage {
        guard let cg = self.cgImage else { return self }

        let width = cg.width
        let height = cg.height

        guard let dataProvider = cg.dataProvider,
              let data = dataProvider.data,
              let ptr = CFDataGetBytePtr(data) else { return self }

        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width

        func color(atX x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
            let idx = y * bytesPerRow + x * bytesPerPixel
            return (ptr[idx], ptr[idx+1], ptr[idx+2])
        }

        func isSimilar(_ c1: (UInt8,UInt8,UInt8), _ c2: (UInt8,UInt8,UInt8)) -> Bool {
            let dr = Int(c1.0) - Int(c2.0)
            let dg = Int(c1.1) - Int(c2.1)
            let db = Int(c1.2) - Int(c2.2)
            return (dr*dr + dg*dg + db*db) <= colorTolerance*colorTolerance
        }

        // Determine uniform rows/cols
        var top = 0
        let edgeColorTop = color(atX: 0, y: 0)
        outerTop: for y in 0..<height {
            for x in stride(from: 0, to: width, by: sampleStride) {
                if !isSimilar(edgeColorTop, color(atX: x, y: y)) {
                    break outerTop
                }
            }
            top += 1
        }

        var bottom = height - 1
        let edgeColorBottom = color(atX: 0, y: height - 1)
        outerBottom: for y in stride(from: height - 1, through: 0, by: -1) {
            for x in stride(from: 0, to: width, by: sampleStride) {
                if !isSimilar(edgeColorBottom, color(atX: x, y: y)) {
                    break outerBottom
                }
            }
            bottom -= 1
        }

        var left = 0
        let edgeColorLeft = color(atX: 0, y: 0)
        outerLeft: for x in 0..<width {
            for y in stride(from: 0, to: height, by: sampleStride) {
                if !isSimilar(edgeColorLeft, color(atX: x, y: y)) {
                    break outerLeft
                }
            }
            left += 1
        }

        var right = width - 1
        let edgeColorRight = color(atX: width - 1, y: 0)
        outerRight: for x in stride(from: width - 1, through: 0, by: -1) {
            for y in stride(from: 0, to: height, by: sampleStride) {
                if !isSimilar(edgeColorRight, color(atX: x, y: y)) {
                    break outerRight
                }
            }
            right -= 1
        }

        // Ensure valid crop rectangle
        if right <= left || bottom <= top { return self }

        // If borders negligible (<1px) skip
        if left == 0 && top == 0 && right == width - 1 && bottom == height - 1 { return self }

        let rect = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        guard let cropped = cg.cropping(to: rect) else { return self }
        return UIImage(cgImage: cropped, scale: scale, orientation: imageOrientation)
    }
} 