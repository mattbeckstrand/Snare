import Foundation
import SwiftUI

@MainActor
class ImageCacheService: ObservableObject {
    static let shared = ImageCacheService()
    
    private var cache = NSCache<NSString, UIImage>()
    private var loadingTasks: [String: Task<UIImage, Error>] = [:]
    
    // MARK: - PHASE 1 OPTIMIZATION: Increased concurrent downloads
    actor DownloadLimiter {
        private let maxConcurrent: Int
        private var current: Int = 0
        init(maxConcurrent: Int = 16) { self.maxConcurrent = maxConcurrent } // PHASE 1: Increased from 8 to 16
        func acquire() async {
            while current >= maxConcurrent { await Task.yield() }
            current += 1
        }
        func release() { current -= 1 }
    }

    private let downloadLimiter = DownloadLimiter(maxConcurrent: 16) // PHASE 1: Increased from 8 to 16
    
    // Enhanced preloading queue
    private var preloadQueue: Set<String> = []
    private var preloadTask: Task<Void, Never>?
    
    // Performance tracking
    private var cacheHits = 0
    private var cacheMisses = 0
    
    // PHASE 1 OPTIMIZATION: Increased preloading for better performance
    private let maxConcurrentPreloads = 3 // PHASE 1: Increased from 1 to 3
    private var activePreloads = 0
    
    init() {
        // PHASE 1 OPTIMIZATION: Optimized cache limits for better performance
        cache.countLimit = 300 // PHASE 1: Reduced from 500 to 300 for better memory management
        cache.totalCostLimit = 1024 * 1024 * 100 // PHASE 1: Reduced from 200MB to 100MB
        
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
        let cost = image.jpegData(compressionQuality: 0.8)?.count ?? 0 // PHASE 1: Reduced quality for better memory usage
        cache.setObject(image, forKey: urlString as NSString, cost: cost)
    }

    /// Remove a single image from the cache (e.g. when the user updates their avatar).
    func removeImage(for urlString: String) {
        cache.removeObject(forKey: urlString as NSString)
    }
    
    func isLoading(urlString: String) -> Bool {
        return loadingTasks[urlString] != nil
    }
    
    /// PHASE 1 OPTIMIZATION: Enhanced image loading with optimized error handling and progressive loading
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
        
        // PHASE 1 OPTIMIZATION: Create new loading task with higher priority for profile avatars
        let loadingTask = Task.detached(priority: .userInitiated) { () -> UIImage in
            if Thread.isMainThread {
                print("[ImageCacheService] ⚠️ performImageLoad starting on MAIN thread despite detached – will continue but prefer background")
            }
            do {
                return try await withTimeout(seconds: 8) { // PHASE 1: Reduced timeout from 10 to 8 seconds
                    return try await self.performImageLoad(urlString: urlString)
                }
            } catch {
                throw error
            }
        }
        
        loadingTasks[urlString] = loadingTask
        
        do {
            let image = try await loadingTask.value
            await MainActor.run {
                self.cacheImage(image, for: urlString)
                self.loadingTasks.removeValue(forKey: urlString)
            }
            return image
        } catch {
            await MainActor.run {
                self.loadingTasks.removeValue(forKey: urlString)
            }
            throw error
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Preload image with priority for profile avatars
    func preloadImage(urlString: String, priority: TaskPriority = .utility) {
        guard !urlString.isEmpty else { return }
        
        // Don't preload if already cached or loading
        if getImage(from: urlString) != nil || isLoading(urlString: urlString) {
            return
        }
        
        // PHASE 1 OPTIMIZATION: Use higher priority for profile avatars
        let preloadTask = Task.detached(priority: priority) { () -> UIImage in
            if Thread.isMainThread {
                print("[ImageCacheService] ⚠️ preloadImage starting on MAIN thread despite detached – will continue but prefer background")
            }
            do {
                return try await withTimeout(seconds: 8) {
                    let image = try await self.performImageLoad(urlString: urlString)
                    print("✅ [ImageCacheService] Preloaded image: \(urlString)")
                    return image
                }
            } catch {
                throw error
            }
        }
        
        // Store task to prevent duplicate preloads
        loadingTasks[urlString] = preloadTask
        
        // Clean up the task after completion
        Task {
            do {
                let image = try await preloadTask.value
                await MainActor.run {
                    self.cacheImage(image, for: urlString)
                    self.loadingTasks.removeValue(forKey: urlString)
                }
            } catch {
                print("❌ [ImageCacheService] Failed to preload image: \(urlString) - \(error)")
                await MainActor.run {
                    self.loadingTasks.removeValue(forKey: urlString)
                }
            }
        }
    }
    
    /// SEAMLESS LOADING: Immediate preload for profile pictures with highest priority
    func immediatePreloadProfileImage(urlString: String) {
        guard !urlString.isEmpty else { return }
        
        // Don't preload if already cached or loading
        if getImage(from: urlString) != nil || isLoading(urlString: urlString) {
            return
        }
        
        // SEAMLESS LOADING: Use highest priority for immediate profile picture loading
        let preloadTask = Task.detached(priority: .userInitiated) { () -> UIImage in
            do {
                return try await withTimeout(seconds: 3) { // Even shorter timeout for seamless loading
                    let image = try await self.performImageLoad(urlString: urlString)
                    print("⚡ [ImageCacheService] Seamless preload completed: \(urlString)")
                    return image
                }
            } catch {
                throw error
            }
        }
        
        // Store task to prevent duplicate preloads
        loadingTasks[urlString] = preloadTask
        
        // Clean up the task after completion
        Task {
            do {
                let image = try await preloadTask.value
                await MainActor.run {
                    self.cacheImage(image, for: urlString)
                    self.loadingTasks.removeValue(forKey: urlString)
                }
            } catch {
                print("❌ [ImageCacheService] Failed to seamless preload: \(urlString) - \(error)")
                await MainActor.run {
                    self.loadingTasks.removeValue(forKey: urlString)
                }
            }
        }
    }
    
    /// PHASE 2 OPTIMIZATION: Batch preload profile images with high priority
    func batchPreloadProfileImages(urls: [String]) {
        let newUrls = urls.filter { !preloadQueue.contains($0) && getImage(from: $0) == nil }
        
        if !newUrls.isEmpty {
            // Add to preload queue with high priority
            preloadQueue.formUnion(newUrls)
            
            // LAZY LOADING: Only preload first 2 images immediately for better performance
            let immediateUrls = Array(newUrls.prefix(2))
            for url in immediateUrls {
                immediatePreloadProfileImage(urlString: url)
            }
            
            print("⚡ [ImageCacheService] Batch preloading \(newUrls.count) profile images (immediate: \(immediateUrls.count))")
        }
    }
    
    /// LAZY LOADING: Preload upcoming images based on scroll position
    func preloadUpcomingImages(urls: [String], currentIndex: Int, preloadCount: Int = 3) {
        let upcomingIndices = Array(currentIndex + 1..<min(currentIndex + 1 + preloadCount, urls.count))
        let upcomingUrls = upcomingIndices.compactMap { index in
            guard index < urls.count else { return nil }
            return urls[index]
        }.filter { !preloadQueue.contains($0) && getImage(from: $0) == nil }
        
        if !upcomingUrls.isEmpty {
            // Add to preload queue with medium priority
            preloadQueue.formUnion(upcomingUrls)
            print("🔄 [ImageCacheService] Preloading \(upcomingUrls.count) upcoming images from index \(currentIndex)")
        }
    }
    
    /// PHASE 1 OPTIMIZATION: Enhanced image loading with better error handling for profile avatars
    private func performImageLoad(urlString: String) async throws -> UIImage {
        print("[ImageCacheService] 🚚 performImageLoad BEGIN url=\(urlString) | main? \(Thread.isMainThread)")
        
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
        
        // Throttle concurrently with async limiter (does NOT block the main thread)
        await downloadLimiter.acquire()
        defer { Task { await downloadLimiter.release() } }
        print("[ImageCacheService] 🔓 Limiter acquired url=\(urlString) | main? \(Thread.isMainThread)")

        let (data, response) = try await URLSession.shared.data(from: url)
        print("[ImageCacheService] 📡 HTTP response for url=\(urlString) received | size=\(data.count) bytes")
        
        // Check HTTP response status
        if let httpResponse = response as? HTTPURLResponse {
            if httpResponse.statusCode != 200 {
                print("[ImageCacheService] ❌ HTTP error \(httpResponse.statusCode) for url=\(urlString)")
                throw URLError(.badServerResponse)
            }
        }
        
        // Debug small responses that might be error messages
        if data.count < 1000 {
            if let responseString = String(data: data, encoding: .utf8) {
                print("[ImageCacheService] 🔍 Small response content (\(data.count) bytes): \(responseString)")
            }
        }
        
        guard let image = UIImage(data: data) else {
            print("[ImageCacheService] ❌ Failed to decode image data url=\(urlString)")
            // Log first 200 bytes of response to help debug
            if data.count > 0 {
                let previewData = data.prefix(200)
                if let preview = String(data: previewData, encoding: .utf8) {
                    print("[ImageCacheService] 🔍 Response preview: \(preview)")
                }
            }
            throw URLError(.badServerResponse)
        }
        
        // Calculate cost for the cache
        let cost = data.count
        
        // Cache the image
        await MainActor.run {
            print("[ImageCacheService] 💾 Caching image & exit url=\(urlString)")
            self.cache.setObject(image, forKey: urlString as NSString, cost: cost)
        }
        
        return image
    }
    
    /// PHASE 1 OPTIMIZATION: Batch preload images for better performance
    func batchPreloadImages(urls: [String]) {
        let newUrls = urls.filter { !preloadQueue.contains($0) && getImage(from: $0) == nil }
        
        if !newUrls.isEmpty {
            preloadQueue.formUnion(newUrls)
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
    
    // Debug helper to check cache pressure
    func logCacheStatus() {
        let stats = getCacheStats()
        print("[ImageCache] Cache Status - Count: \(cache.countLimit), Cost: \(cache.totalCostLimit/1024/1024)MB, Hits: \(stats.hits), Misses: \(stats.misses), Hit Rate: \(String(format: "%.1f", stats.hitRate * 100))%")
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
        // Log cache evictions to understand pressure
        print("🗑️ [ImageCache] Evicting cached image - cache is full")
    }
}

// MARK: - Timeout Helper
// Note: withTimeout function is defined in HomeViewCacheManager.swift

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
        
        loadingTask = Task.detached(priority: .userInitiated) { // SEAMLESS LOADING: Higher priority for profile images
            let logPrefix = "[CachedAsyncImage]"
            print("\(logPrefix) ⏳ Start load for URL: \(urlString) | thread main? \(Thread.isMainThread)")
            // Ensure loading flag reset on completion (without async in defer)
            defer {
                Task { @MainActor in
                    print("\(logPrefix) ✅ Finished load for URL: \(urlString) | thread main? \(Thread.isMainThread)")
                    isLoading = false
                }
            }

            var retryCount = 0
            let maxRetries = 1 // SEAMLESS LOADING: Reduced to 1 retry for faster performance

            while retryCount < maxRetries && !Task.isCancelled {
                do {
                    // Heavy work off the main thread
                    let loadedImage = try await ImageCacheService.shared.loadImage(from: urlString)
                    print("\(logPrefix) 📥 Image data downloaded for URL: \(urlString)")

                    // Switch back to the main actor for UI update & identity checks
                    try Task.checkCancellation()
                    await MainActor.run {
                        print("\(logPrefix) 🎨 Applying image to UI for URL: \(urlString) | thread main? \(Thread.isMainThread)")
                        guard self.urlString == urlString else { return }
                        self.image = loadedImage
                    }
                    return

                } catch is CancellationError {
                    return   // Task was cancelled; just exit
                } catch {
                    print("\(logPrefix) ⚠️ Error loading URL: \(urlString) – retry \(retryCount + 1)")
                    retryCount += 1
                    if retryCount < maxRetries {
                        // SEAMLESS LOADING: Faster retry for better performance
                        let delay = Double(retryCount) * 0.2
                        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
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
