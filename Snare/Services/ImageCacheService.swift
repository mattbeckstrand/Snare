import Foundation
import SwiftUI

@MainActor
class ImageCacheService: ObservableObject {
    static let shared = ImageCacheService()
    
    private var cache = NSCache<NSString, UIImage>()
    private var loadingTasks: [String: Task<UIImage, Error>] = [:]
    
    init() {
        // Increase cache limits significantly
        cache.countLimit = 200 // More images
        cache.totalCostLimit = 1024 * 1024 * 100 // 100MB limit
        
        // Set delegate to get notified of evictions
        cache.delegate = CacheDelegate()
        
        // Make cache more persistent
        cache.evictsObjectsWithDiscardedContent = false
        
        print("🏁 ImageCacheService initialized with limits: \(cache.countLimit) items, \(cache.totalCostLimit / 1024 / 1024)MB")
    }
    
    func getImage(from urlString: String) -> UIImage? {
        let cachedImage = cache.object(forKey: urlString as NSString)
        return cachedImage
    }
    
    func cacheImage(_ image: UIImage, for urlString: String) {
        let cost = image.jpegData(compressionQuality: 1.0)?.count ?? 0
        cache.setObject(image, forKey: urlString as NSString, cost: cost)
        print("💾 Manually cached image: \(String(urlString.suffix(30))) (cost: \(cost / 1024)KB)")
    }
    
    func isLoading(urlString: String) -> Bool {
        return loadingTasks[urlString] != nil
    }
    
    func loadImage(from urlString: String) async throws -> UIImage {
        print("📦 Loading image: \(String(urlString.suffix(30)))")
        
        // Check if already cached
        if let cachedImage = cache.object(forKey: urlString as NSString) {
            return cachedImage
        }
        
        // Check if already loading - return the existing task
        if let existingTask = loadingTasks[urlString] {
            print("⏳ Already loading, waiting for existing task: \(String(urlString.suffix(30)))")
            return try await existingTask.value
        }
        
        // Create new loading task
        let loadingTask = Task<UIImage, Error> {
            // Handle SVG data URLs
            if urlString.hasPrefix("data:image/svg+xml;base64,") {
                let base64String = String(urlString.dropFirst("data:image/svg+xml;base64,".count))
                guard let svgData = Data(base64Encoded: base64String),
                      let svgString = String(data: svgData, encoding: .utf8) else {
                    print("❌ Invalid SVG data URL")
                    throw URLError(.badURL)
                }
                
                // Convert SVG to UIImage
                if let image = createImageFromSVG(svgString) {
                    print("✅ Created image from SVG data URL")
                    return image
                } else {
                    print("❌ Failed to create image from SVG")
                    throw URLError(.badServerResponse)
                }
            }
            
            guard let url = URL(string: urlString) else {
                print("❌ Invalid URL: \(urlString)")
                throw URLError(.badURL)
            }
            
            print("🌐 Downloading image: \(String(urlString.suffix(30)))")
            let (data, response) = try await URLSession.shared.data(from: url)
            
            // Check HTTP response status
            if let httpResponse = response as? HTTPURLResponse {
                print("📡 HTTP Response: \(httpResponse.statusCode) for \(String(urlString.suffix(30)))")
                if httpResponse.statusCode != 200 {
                    print("❌ HTTP Error \(httpResponse.statusCode) for: \(String(urlString.suffix(30)))")
                    throw URLError(.badServerResponse)
                }
            }
            
            guard let image = UIImage(data: data) else {
                print("❌ Invalid image data for: \(String(urlString.suffix(30))) (data size: \(data.count) bytes)")
                throw URLError(.badServerResponse)
            }
            
            // Calculate cost for the cache (rough estimate based on image size)
            let cost = data.count
            
            // Cache the image
            await MainActor.run {
                self.cache.setObject(image, forKey: urlString as NSString, cost: cost)
                print("💾 Cached image: \(String(urlString.suffix(30))) (cost: \(cost / 1024)KB)")
                print("📊 Cache now has ~\(self.getApproximateItemCount()) items")
            }
            
            return image
        }
        
        // Store the task
        loadingTasks[urlString] = loadingTask
        
        do {
            let image = try await loadingTask.value
            loadingTasks.removeValue(forKey: urlString)
            return image
        } catch {
            loadingTasks.removeValue(forKey: urlString)
            print("❌ Failed to load image: \(String(urlString.suffix(30))) - \(error.localizedDescription)")
            if let urlError = error as? URLError {
                print("   URLError code: \(urlError.code.rawValue)")
            }
            throw error
        }
    }
    
    func clearCache() {
        cache.removeAllObjects()
        // Cancel any ongoing tasks
        loadingTasks.values.forEach { $0.cancel() }
        loadingTasks.removeAll()
        print("🗑️ Cache cleared")
    }
    
    func getCacheStats() -> (limit: Int, totalCostLimit: Int) {
        return (limit: cache.countLimit, totalCostLimit: cache.totalCostLimit)
    }
    
    // Approximate item count (NSCache doesn't provide exact count)
    private func getApproximateItemCount() -> Int {
        // This is a rough estimate - we can't get exact count from NSCache
        return loadingTasks.count
    }
    
    // Force preload a specific image
    func preloadImage(urlString: String) {
        guard !urlString.isEmpty else { return }
        
        if getImage(from: urlString) != nil {
            print("⚡ Image already cached: \(String(urlString.suffix(30)))")
            return
        }
        
        Task {
            do {
                _ = try await loadImage(from: urlString)
                print("⚡ Preloaded image: \(String(urlString.suffix(30)))")
            } catch {
                print("⚡ Failed to preload image: \(String(urlString.suffix(30)))")
            }
        }
    }
    
    // Helper method to convert SVG string to UIImage
    private func createImageFromSVG(_ svgString: String) -> UIImage? {
        guard let svgData = svgString.data(using: .utf8) else { return nil }
        
        // Create a simple rasterized version using Core Graphics
        let size = CGSize(width: 300, height: 300)
        
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        defer { UIGraphicsEndImageContext() }
        
        // For now, create a simple fallback since full SVG parsing is complex
        // Extract color and text from the SVG string
        let colorPattern = "fill=\"#([^\"]+)\""
        let textPattern = ">([^<]+)</text>"
        
        var bgColor = UIColor(red: 0.31, green: 0.27, blue: 0.90, alpha: 1.0) // Default blue
        var displayText = "♪"
        
        if let colorMatch = svgString.range(of: colorPattern, options: .regularExpression) {
            let colorHex = String(svgString[colorMatch]).replacingOccurrences(of: "fill=\"#", with: "").replacingOccurrences(of: "\"", with: "")
            bgColor = UIColor(hex: colorHex) ?? bgColor
        }
        
        if let textMatch = svgString.range(of: textPattern, options: .regularExpression) {
            let fullMatch = String(svgString[textMatch])
            let startIndex = fullMatch.index(fullMatch.startIndex, offsetBy: 1)
            let endIndex = fullMatch.index(fullMatch.endIndex, offsetBy: -7) // Remove "</text>"
            displayText = String(fullMatch[startIndex..<endIndex])
        }
        
        // Draw the background
        let rect = CGRect(origin: .zero, size: size)
        bgColor.setFill()
        UIRectFill(rect)
        
        // Draw the text
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 48),
            .foregroundColor: UIColor.white
        ]
        
        let attributedString = NSAttributedString(string: displayText, attributes: attributes)
        let textSize = attributedString.size()
        let textRect = CGRect(
            x: (size.width - textSize.width) / 2,
            y: (size.height - textSize.height) / 2,
            width: textSize.width,
            height: textSize.height
        )
        
        attributedString.draw(in: textRect)
        
        return UIGraphicsGetImageFromCurrentImageContext()
    }
}

extension UIColor {
    convenience init?(hex: String) {
        let r, g, b: CGFloat
        
        if hex.hasPrefix("#") {
            let start = hex.index(hex.startIndex, offsetBy: 1)
            let hexColor = String(hex[start...])
            
            if hexColor.count == 6 {
                let scanner = Scanner(string: hexColor)
                var hexNumber: UInt64 = 0
                
                if scanner.scanHexInt64(&hexNumber) {
                    r = CGFloat((hexNumber & 0xff0000) >> 16) / 255
                    g = CGFloat((hexNumber & 0x00ff00) >> 8) / 255
                    b = CGFloat(hexNumber & 0x0000ff) / 255
                    
                    self.init(red: r, green: g, blue: b, alpha: 1)
                    return
                }
            }
        }
        
        return nil
    }
}

// Cache delegate to monitor evictions
private class CacheDelegate: NSObject, NSCacheDelegate {
    func cache(_ cache: NSCache<AnyObject, AnyObject>, willEvictObject obj: AnyObject) {
        print("⚠️ Cache evicting object due to memory pressure")
    }
}

struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let urlString: String?
    let content: (Image) -> Content
    let placeholder: () -> Placeholder
    
    @State private var image: UIImage?
    @State private var isLoading = false
    @State private var loadingTask: Task<Void, Never>?
    
    init(
        urlString: String?,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.urlString = urlString
        self.content = content
        self.placeholder = placeholder
        
        // Check cache immediately when view is created
        if let urlString = urlString, !urlString.isEmpty {
            let cachedImage = ImageCacheService.shared.getImage(from: urlString)
            self._image = State(initialValue: cachedImage)
        }
    }
    
    var body: some View {
        Group {
            if let image = image {
                content(Image(uiImage: image))
            } else {
                placeholder()
                    .onAppear {
                        startLoadingWithRetry()
                    }
                    .onChange(of: urlString) { _ in
                        handleURLChange()
                    }
            }
        }
        .onDisappear {
            // Cancel loading task when view disappears
            loadingTask?.cancel()
            loadingTask = nil
        }
    }
    
    private func handleURLChange() {
        // Cancel any existing loading task
        loadingTask?.cancel()
        loadingTask = nil
        
        // Reset state for new URL
        image = nil
        isLoading = false
        
        // Check cache for new URL immediately
        if let urlString = urlString, !urlString.isEmpty {
            if let cachedImage = ImageCacheService.shared.getImage(from: urlString) {
                image = cachedImage
                return
            }
        }
        
        // Start loading new image
        startLoadingWithRetry()
    }
    
    private func startLoadingWithRetry() {
        guard let urlString = urlString, !urlString.isEmpty else { 
            image = nil
            return 
        }
        
        // Cancel any existing task
        loadingTask?.cancel()
        
        // Check cache first
        if let cachedImage = ImageCacheService.shared.getImage(from: urlString) {
            image = cachedImage
            return
        }
        
        // Don't start loading if already loading
        guard !isLoading else { return }
        
        // Start loading with retry mechanism
        isLoading = true
        loadingTask = Task { @MainActor in
            defer { isLoading = false }
            
            do {
                // Try to load the image
                let loadedImage = try await ImageCacheService.shared.loadImage(from: urlString)
                
                // Only update if this view still exists and URL hasn't changed
                guard !Task.isCancelled, self.urlString == urlString else { return }
                
                self.image = loadedImage
                
            } catch {
                // If loading failed, check cache one more time in case another view loaded it
                guard !Task.isCancelled, self.urlString == urlString else { return }
                
                if let cachedImage = ImageCacheService.shared.getImage(from: urlString) {
                    self.image = cachedImage
                } else {
                    print("Failed to load image from \(urlString): \(error)")
                }
            }
        }
    }
}

// Convenience initializer for simpler usage
extension CachedAsyncImage where Content == Image, Placeholder == AnyView {
    init(urlString: String?, defaultImage: String = "photo") {
        self.init(
            urlString: urlString,
            content: { $0.resizable() },
            placeholder: {
                AnyView(
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: defaultImage)
                                .font(.largeTitle)
                                .foregroundColor(.gray)
                        )
                )
            }
        )
    }
} 
