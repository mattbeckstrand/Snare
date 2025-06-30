import Foundation
import SwiftUI

@MainActor
class ImageCacheService: ObservableObject {
    static let shared = ImageCacheService()
    
    private var cache = NSCache<NSString, UIImage>()
    private var loadingUrls = Set<String>()
    
    init() {
        cache.countLimit = 100
        cache.totalCostLimit = 1024 * 1024 * 50 // 50MB limit
    }
    
    func getImage(from urlString: String) -> UIImage? {
        return cache.object(forKey: urlString as NSString)
    }
    
    func isLoading(urlString: String) -> Bool {
        return loadingUrls.contains(urlString)
    }
    
    func loadImage(from urlString: String) async throws -> UIImage {
        // Check if already cached
        if let cachedImage = cache.object(forKey: urlString as NSString) {
            return cachedImage
        }
        
        // Check if already loading
        if loadingUrls.contains(urlString) {
            // Wait for it to complete
            try await Task.sleep(nanoseconds: 100_000_000) // 100ms
            return try await loadImage(from: urlString)
        }
        
        // Start loading
        loadingUrls.insert(urlString)
        defer { loadingUrls.remove(urlString) }
        
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        
        let (data, _) = try await URLSession.shared.data(from: url)
        
        guard let image = UIImage(data: data) else {
            throw URLError(.badServerResponse)
        }
        
        // Cache the image
        cache.setObject(image, forKey: urlString as NSString)
        
        return image
    }
    
    func clearCache() {
        cache.removeAllObjects()
    }
}

struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let urlString: String?
    let content: (Image) -> Content
    let placeholder: () -> Placeholder
    
    @StateObject private var cacheService = ImageCacheService.shared
    @State private var image: UIImage?
    @State private var isLoading = false
    
    init(
        urlString: String?,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.urlString = urlString
        self.content = content
        self.placeholder = placeholder
    }
    
    var body: some View {
        Group {
            if let image = image {
                content(Image(uiImage: image))
            } else {
                placeholder()
                    .onAppear {
                        loadImage()
                    }
            }
        }
    }
    
    private func loadImage() {
        guard let urlString = urlString, !urlString.isEmpty else { return }
        
        // Check cache first
        if let cachedImage = cacheService.getImage(from: urlString) {
            self.image = cachedImage
            return
        }
        
        // Check if already loading
        if cacheService.isLoading(urlString: urlString) {
            return
        }
        
        // Start loading
        isLoading = true
        Task {
            do {
                let loadedImage = try await cacheService.loadImage(from: urlString)
                await MainActor.run {
                    self.image = loadedImage
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
                print("Failed to load image from \(urlString): \(error)")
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