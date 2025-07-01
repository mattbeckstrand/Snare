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
        if cachedImage != nil {
            print("🟢 Cache HIT for: \(String(urlString.suffix(30)))")
        } else {
            print("🔴 Cache MISS for: \(String(urlString.suffix(30)))")
        }
        return cachedImage
    }
    
    func isLoading(urlString: String) -> Bool {
        return loadingTasks[urlString] != nil
    }
    
    func loadImage(from urlString: String) async throws -> UIImage {
        print("📦 Loading image: \(String(urlString.suffix(30)))")
        
        // Check if already cached
        if let cachedImage = cache.object(forKey: urlString as NSString) {
            print("✅ Found in cache during load: \(String(urlString.suffix(30)))")
            return cachedImage
        }
        
        // Check if already loading - return the existing task
        if let existingTask = loadingTasks[urlString] {
            print("⏳ Already loading, waiting for existing task: \(String(urlString.suffix(30)))")
            return try await existingTask.value
        }
        
        // Create new loading task
        let loadingTask = Task<UIImage, Error> {
            guard let url = URL(string: urlString) else {
                throw URLError(.badURL)
            }
            
            print("🌐 Downloading image: \(String(urlString.suffix(30)))")
            let (data, _) = try await URLSession.shared.data(from: url)
            
            guard let image = UIImage(data: data) else {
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
            print("❌ Failed to load image: \(String(urlString.suffix(30))) - \(error)")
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
                        loadImageIfNeeded()
                    }
                    .onChange(of: urlString) { _ in
                        handleURLChange()
                    }
            }
        }
    }
    
    private func handleURLChange() {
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
        loadImageIfNeeded()
    }
    
    private func loadImageIfNeeded() {
        guard let urlString = urlString, !urlString.isEmpty else { 
            image = nil
            return 
        }
        
        // Double-check cache (in case it was cached between init and onAppear)
        if let cachedImage = ImageCacheService.shared.getImage(from: urlString) {
            image = cachedImage
            return
        }
        
        // Don't start loading if already loading
        guard !isLoading else { return }
        
        // Start loading
        isLoading = true
        Task {
            do {
                let loadedImage = try await ImageCacheService.shared.loadImage(from: urlString)
                await MainActor.run {
                    // Only update if the URL hasn't changed
                    if self.urlString == urlString {
                        self.image = loadedImage
                    }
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
