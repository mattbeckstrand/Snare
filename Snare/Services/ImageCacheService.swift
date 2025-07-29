import Foundation
import SwiftUI

@MainActor
class ImageCacheService: ObservableObject {
    static let shared = ImageCacheService()
    
    private var cache = NSCache<NSString, UIImage>()
    private var loadingTasks: [String: Task<UIImage, Error>] = [:]
    // Limit concurrent downloads to match iOS per-host connection limit
    private let downloadSemaphore = DispatchSemaphore(value: 6)
    
    // Enhanced preloading queue
    private var preloadQueue: Set<String> = []
    private var preloadTask: Task<Void, Never>?
    
    // Performance tracking
    private var cacheHits = 0
    private var cacheMisses = 0
    
    // Preloading configuration
    private let maxConcurrentPreloads = 1 // PERFORMANCE: Reduced from 3 to reduce memory pressure
    private var activePreloads = 0
    
    init() {
        // Increase cache limits significantly for better performance
        cache.countLimit = 500 // More images for better UX
        cache.totalCostLimit = 1024 * 1024 * 200 // 200MB limit
        
        // Set delegate to get notified of evictions
        cache.delegate = CacheDelegate()
        
        // Make cache more persistent
        cache.evictsObjectsWithDiscardedContent = false
        
        // Start preloading task
        startPreloadingTask()
    }
    
    func getImage(from urlString: String) -> UIImage? {
        let cachedImage = cache.object(forKey: urlString as NSString)
        
        if cachedImage != nil {
            cacheHits += 1
        } else {
            cacheMisses += 1
        }
        
        return cachedImage
    }
    
    func cacheImage(_ image: UIImage, for urlString: String) {
        let cost = image.jpegData(compressionQuality: 1.0)?.count ?? 0
        cache.setObject(image, forKey: urlString as NSString, cost: cost)
    }

    /// Remove a single image from the cache (e.g. when the user updates their avatar).
    func removeImage(for urlString: String) {
        cache.removeObject(forKey: urlString as NSString)
    }
    
    func isLoading(urlString: String) -> Bool {
        return loadingTasks[urlString] != nil
    }
    
    /// Enhanced image loading with optimized error handling
    func loadImage(from urlString: String) async throws -> UIImage {
        
        // Check if already cached
        if let cachedImage = cache.object(forKey: urlString as NSString) {
            cacheHits += 1
            return cachedImage
        }
        
        cacheMisses += 1
        
        // Check if already loading - return the existing task
        if let existingTask = loadingTasks[urlString] {
            return try await existingTask.value
        }
        
        // Create new loading task with timeout
        let loadingTask = Task<UIImage, Error> {
            return try await withTimeout(seconds: 10) {
                return try await self.performImageLoad(urlString: urlString)
            }
        }
        
        // Store the task
        loadingTasks[urlString] = loadingTask
        
        do {
            let image = try await loadingTask.value
            loadingTasks.removeValue(forKey: urlString)
            return image
        } catch {
            loadingTasks.removeValue(forKey: urlString)
            throw error
        }
    }
    
    /// Optimized image loading with better error handling
    private func performImageLoad(urlString: String) async throws -> UIImage {
        // Handle SVG data URLs
        if urlString.hasPrefix("data:image/svg+xml;base64,") {
            let base64String = String(urlString.dropFirst("data:image/svg+xml;base64,".count))
            guard let svgData = Data(base64Encoded: base64String),
                  let svgString = String(data: svgData, encoding: .utf8) else {
                throw URLError(.badURL)
            }
            
            // Convert SVG to UIImage
            if let image = createImageFromSVG(svgString) {
                return image
            } else {
                throw URLError(.badServerResponse)
            }
        }
        
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        
        // Throttle concurrent downloads
        downloadSemaphore.wait()
        defer { downloadSemaphore.signal() }

        let (data, response) = try await URLSession.shared.data(from: url)
        
        // Check HTTP response status
        if let httpResponse = response as? HTTPURLResponse {
            if httpResponse.statusCode != 200 {
                throw URLError(.badServerResponse)
            }
        }
        
        guard let image = UIImage(data: data) else {
            throw URLError(.badServerResponse)
        }
        
        // Calculate cost for the cache
        let cost = data.count
        
        // Cache the image
        await MainActor.run {
            self.cache.setObject(image, forKey: urlString as NSString, cost: cost)
        }
        
        return image
    }
    
    /// Batch preload images for better performance
    func batchPreloadImages(urls: [String]) {
        let newUrls = urls.filter { !preloadQueue.contains($0) && getImage(from: $0) == nil }
        
        if !newUrls.isEmpty {
            preloadQueue.formUnion(newUrls)
        }
    }
    
    /// Preload a specific image with priority
    func preloadImage(urlString: String, priority: TaskPriority = .medium) {
        guard !urlString.isEmpty else { return }
        
        if getImage(from: urlString) != nil {
            return
        }
        
        Task(priority: priority) {
            do {
                _ = try await loadImage(from: urlString)
            } catch {
                // Silent failure for preloading
            }
        }
    }
    
    /// Preload artwork for better performance
    func preloadArtwork(for urls: [String]) {
        for url in urls {
            if !preloadQueue.contains(url) && !isLoading(urlString: url) && getImage(from: url) == nil {
                preloadQueue.insert(url)
            }
        }
        
        // Trigger preloading if not already running
        if preloadTask == nil {
            startPreloadingTask()
        }
    }
    
    /// Start the preloading task
    private func startPreloadingTask() {
        preloadTask = Task {
            while !Task.isCancelled {
                // Process preload queue
                while !preloadQueue.isEmpty && activePreloads < maxConcurrentPreloads {
                    let url = preloadQueue.removeFirst()
                    activePreloads += 1
                    
                    Task {
                        do {
                            _ = try await loadImage(from: url)
                        } catch {
                            // Silently fail for preloading
                        }
                        activePreloads -= 1
                    }
                }
                
                // Wait before next iteration
                try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
            }
        }
    }
    
    func clearCache() {
        cache.removeAllObjects()
        // Cancel any ongoing tasks
        loadingTasks.values.forEach { $0.cancel() }
        loadingTasks.removeAll()
        preloadQueue.removeAll()
        
        // Reset performance counters
        cacheHits = 0
        cacheMisses = 0
    }
    
    func getCacheStats() -> (limit: Int, totalCostLimit: Int, hits: Int, misses: Int, hitRate: Double) {
        let totalRequests = cacheHits + cacheMisses
        let hitRate = totalRequests > 0 ? Double(cacheHits) / Double(totalRequests) : 0.0
        
        return (
            limit: cache.countLimit,
            totalCostLimit: cache.totalCostLimit,
            hits: cacheHits,
            misses: cacheMisses,
            hitRate: hitRate
        )
    }
    
    // Helper method to convert SVG string to UIImage
    private func createImageFromSVG(_ svgString: String) -> UIImage? {
        // Create a simple placeholder for SVG content
        let size = CGSize(width: 100, height: 100)
        let renderer = UIGraphicsImageRenderer(size: size)
        
        return renderer.image { context in
            let rect = CGRect(origin: .zero, size: size)
            
            // Fill with a gradient background
            let colors = [UIColor.systemBlue.cgColor, UIColor.systemPurple.cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            
            // Add rounded corners
            context.cgContext.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 8).cgPath)
            context.cgContext.clip()
            
            // Add text if available
            if let firstChar = svgString.first {
                let font = UIFont.systemFont(ofSize: 40, weight: .bold)
                let text = String(firstChar).uppercased()
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: UIColor.white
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
    
    deinit {
        preloadTask?.cancel()
    }
}

// MARK: - Cache Delegate

private class CacheDelegate: NSObject, NSCacheDelegate {
    func cache(_ cache: NSCache<AnyObject, AnyObject>, willEvictObject obj: AnyObject) {
        // Optional: Log cache evictions for debugging
        #if DEBUG
        print("🗑️ [ImageCache] Evicting cached image")
        #endif
    }
}

// MARK: - Timeout Helper

private func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw URLError(.timedOut)
        }
        
        guard let result = try await group.next() else {
            throw URLError(.timedOut)
        }
        
        group.cancelAll()
        return result
    }
}

// MARK: - Enhanced CachedAsyncImage

struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let urlString: String?
    let content: (Image) -> Content
    let placeholder: () -> Placeholder
    
    @State private var image: UIImage?
    @State private var isLoading = false
    @State private var loadingTask: Task<Void, Never>?
    
    // Performance optimization: track reload version
    @StateObject private var reloadManager = ImageReloadManager.shared
    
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
                    .onChange(of: urlString) { _, _ in
                        handleURLChange()
                    }
                    .onChange(of: reloadManager.version) { _, _ in
                        handleReloadRequest()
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
        // Cancel existing task
        loadingTask?.cancel()
        loadingTask = nil
        
        // Update image based on new URL
        if let urlString = urlString, !urlString.isEmpty {
            let cachedImage = ImageCacheService.shared.getImage(from: urlString)
            self.image = cachedImage
            
            if cachedImage == nil {
                startLoadingWithRetry()
            }
        } else {
            self.image = nil
        }
    }
    
    private func handleReloadRequest() {
        // Clear current image and reload
        self.image = nil
        startLoadingWithRetry()
    }
    
    private func startLoadingWithRetry() {
        guard let urlString = urlString, !urlString.isEmpty else { return }
        guard !isLoading else { return }
        
        isLoading = true
        
        loadingTask = Task { @MainActor in
            defer { isLoading = false }
            
            var retryCount = 0
            let maxRetries = 3
            
            while retryCount < maxRetries {
                do {
                    // Try to load the image
                    let loadedImage = try await ImageCacheService.shared.loadImage(from: urlString)
                    
                    // Only update if this view still exists and URL hasn't changed
                    guard !Task.isCancelled, self.urlString == urlString else { return }
                    
                    self.image = loadedImage
                    return
                    
                } catch {
                    retryCount += 1
                    
                    if retryCount < maxRetries {
                        // Wait before retry with exponential backoff
                        let delay = Double(retryCount) * 0.5
                        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    } else {
                        // Final attempt failed, check cache one more time
                        guard !Task.isCancelled, self.urlString == urlString else { return }
                        
                        if let cachedImage = ImageCacheService.shared.getImage(from: urlString) {
                            self.image = cachedImage
                        }
                    }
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
