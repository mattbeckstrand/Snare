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
        init(maxConcurrent: Int = 24) { self.maxConcurrent = maxConcurrent } // ULTRA-FAST: Increased from 16 to 24
        func acquire() async {
            while current >= maxConcurrent { await Task.yield() }
            current += 1
        }
        func release() { current -= 1 }
    }

    private let downloadLimiter = DownloadLimiter(maxConcurrent: 24) // ULTRA-FAST: Increased from 16 to 24
    
    // Enhanced preloading queue
    private var preloadQueue: Set<String> = []
    private var preloadTask: Task<Void, Never>?
    
    // Performance tracking
    private var cacheHits = 0
    private var cacheMisses = 0
    
    // ULTRA-FAST: Increased preloading for better performance
    private let maxConcurrentPreloads = 6 // ULTRA-FAST: Increased from 3 to 6
    private var activePreloads = 0
    
    // ULTRA-FAST: Persistent disk cache for profile images
    private let diskCache = DiskImageCache()
    
    // ULTRA-FAST: Profile image optimization
    private let profileImageSize = CGSize(width: 200, height: 200) // Optimized size for profile images
    
    init() {
        // ULTRA-FAST: Optimized cache limits for better performance
        cache.countLimit = 500 // ULTRA-FAST: Increased from 300 to 500 for better hit rates
        cache.totalCostLimit = 1024 * 1024 * 200 // ULTRA-FAST: Increased from 100MB to 200MB
        
        // Set delegate to get notified of evictions
        cache.delegate = CacheDelegate()
        
        // Make cache more persistent
        cache.evictsObjectsWithDiscardedContent = false
        
        // Start preloading task
        startPreloadingTask()
        
        // ULTRA-FAST: Preload critical profile images on startup
        Task {
            await preloadCriticalProfileImages()
        }
    }
    
    // ULTRA-FAST: Preload critical profile images immediately on startup
    private func preloadCriticalProfileImages() async {
        // Preload current user's profile image
        if let currentUser = AuthService.shared.session?.user {
            // Try to get profile from cache first
            if let cachedProfile: Profile = CacheService.shared.load(type: Profile.self, for: "current_user_profile") {
                if let avatarUrl = cachedProfile.avatar_url, !avatarUrl.isEmpty {
                    immediatePreloadProfileImage(urlString: avatarUrl)
                }
            }
        }
        
        // Preload following users' profile images
        if let cachedFollowing: [Profile] = CacheService.shared.load(type: [Profile].self, for: "shared_following_users") {
            let avatarUrls = cachedFollowing.compactMap { $0.avatar_url }.filter { !$0.isEmpty }
            for avatarUrl in avatarUrls.prefix(10) { // Preload first 10
                immediatePreloadProfileImage(urlString: avatarUrl)
            }
        }
    }
    
    func getImage(from urlString: String) async -> UIImage? {
        // ULTRA-FAST: Check memory cache first
        let cachedImage = cache.object(forKey: urlString as NSString)
        
        if cachedImage != nil {
            cacheHits += 1
            return cachedImage
        }
        
        // ULTRA-FAST: Check disk cache for profile images
        if urlString.contains("profile-images") || urlString.contains("avatar") {
            if let diskImage = await diskCache.getImage(for: urlString) {
                // Cache in memory for faster access
                cache.setObject(diskImage, forKey: urlString as NSString, cost: diskImage.jpegData(compressionQuality: 0.8)?.count ?? 0)
                cacheHits += 1
                return diskImage
            }
        }
        
        cacheMisses += 1
        return nil
    }
    
    // ULTRA-FAST: Synchronous version for cache checks (memory only)
    func getImageSync(from urlString: String) -> UIImage? {
        return cache.object(forKey: urlString as NSString)
    }
    
    func cacheImage(_ image: UIImage, for urlString: String) {
        // Use higher quality for profile images to prevent distortion
        let compressionQuality: CGFloat = (urlString.contains("profile-images") || urlString.contains("avatar")) ? 0.9 : 0.8
        let cost = image.jpegData(compressionQuality: compressionQuality)?.count ?? 0
        cache.setObject(image, forKey: urlString as NSString, cost: cost)
        
        // ULTRA-FAST: Also cache to disk for profile images
        if urlString.contains("profile-images") || urlString.contains("avatar") {
            Task {
                await diskCache.saveImage(image, for: urlString)
            }
        }
    }

    /// Remove a single image from the cache (e.g. when the user updates their avatar).
    func removeImage(for urlString: String) {
        cache.removeObject(forKey: urlString as NSString)
        // ULTRA-FAST: Also remove from disk cache
        Task {
            await diskCache.removeImage(for: urlString)
        }
    }
    
    func isLoading(urlString: String) -> Bool {
        return loadingTasks[urlString] != nil
    }
    
    /// ULTRA-FAST: Enhanced image loading with optimized error handling and progressive loading
    func loadImage(from urlString: String) async throws -> UIImage {
        
        // Check if already cached
        if let cachedImage = await getImage(from: urlString) {
            return cachedImage
        }
        
        cacheMisses += 1
        
        // Check if already loading - return the existing task
        if let existingTask = loadingTasks[urlString] {
            return try await existingTask.value
        }
        
        // ULTRA-FAST: Create new loading task with higher priority for profile avatars
        let loadingTask = Task.detached(priority: .userInitiated) { () -> UIImage in
            if Thread.isMainThread {
                print("[ImageCacheService] ⚠️ performImageLoad starting on MAIN thread despite detached – will continue but prefer background")
            }
            do {
                return try await withTimeout(seconds: 5) { // ULTRA-FAST: Reduced timeout from 8 to 5 seconds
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
    
    /// ULTRA-FAST: Preload image with priority for profile avatars
    func preloadImage(urlString: String, priority: TaskPriority = .utility) {
        guard !urlString.isEmpty else { return }
        
        // Don't preload if already cached or loading
        if getImageSync(from: urlString) != nil || isLoading(urlString: urlString) {
            return
        }
        
        // ULTRA-FAST: Use higher priority for profile avatars
        let preloadTask = Task.detached(priority: priority) { () -> UIImage in
            if Thread.isMainThread {
                print("[ImageCacheService] ⚠️ preloadImage starting on MAIN thread despite detached – will continue but prefer background")
            }
            do {
                return try await withTimeout(seconds: 5) { // ULTRA-FAST: Reduced timeout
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
    
    /// ULTRA-FAST: Immediate preload for profile pictures with highest priority
    func immediatePreloadProfileImage(urlString: String) {
        guard !urlString.isEmpty else { return }
        // Skip local asset names (non HTTP) like "logo_bw"
        guard urlString.hasPrefix("http") else { return }
        
        // Don't preload if already cached or loading
        if getImageSync(from: urlString) != nil || isLoading(urlString: urlString) {
            return
        }
        
        // ULTRA-FAST: Use highest priority for immediate profile picture loading
        let preloadTask = Task.detached(priority: .userInitiated) { () -> UIImage in
            do {
                return try await withTimeout(seconds: 2) { // ULTRA-FAST: Even shorter timeout for seamless loading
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
    
    /// ULTRA-FAST: Batch preload profile images with high priority
    func batchPreloadProfileImages(urls: [String]) {
        let newUrls = urls.filter { !preloadQueue.contains($0) && getImageSync(from: $0) == nil }
        
        if !newUrls.isEmpty {
            // Add to preload queue with high priority
            preloadQueue.formUnion(newUrls)
            
            // ULTRA-FAST: Preload more images immediately for better performance
            let immediateUrls = Array(newUrls.prefix(5)) // ULTRA-FAST: Increased from 2 to 5
            for url in immediateUrls {
                immediatePreloadProfileImage(urlString: url)
            }
            
            // print("⚡ [ImageCacheService] Batch preloading \(newUrls.count) profile images (immediate: \(immediateUrls.count))")
        }
    }
    
    /// ULTRA-FAST: Preload upcoming images based on scroll position
    func preloadUpcomingImages(urls: [String], currentIndex: Int, preloadCount: Int = 5) { // ULTRA-FAST: Increased from 3 to 5
        let upcomingIndices = Array(currentIndex + 1..<min(currentIndex + 1 + preloadCount, urls.count))
        let upcomingUrls = upcomingIndices.compactMap { index in
            guard index < urls.count else { return nil }
            return urls[index]
        }.filter { !preloadQueue.contains($0) && getImageSync(from: $0) == nil }
        
        if !upcomingUrls.isEmpty {
            // Add to preload queue with medium priority
            preloadQueue.formUnion(upcomingUrls)
            // print("🔄 [ImageCacheService] Preloading \(upcomingUrls.count) upcoming images from index \(currentIndex)")
        }
    }
    
    /// ULTRA-FAST: Enhanced image loading with better error handling for profile avatars
    private func performImageLoad(urlString: String) async throws -> UIImage {
        // print("[ImageCacheService] 🚚 performImageLoad BEGIN url=\(urlString) | main? \(Thread.isMainThread)")
        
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
        // print("[ImageCacheService] 🔓 Limiter acquired url=\(urlString) | main? \(Thread.isMainThread)")

        let (data, response) = try await URLSession.shared.data(from: url)
        // print("[ImageCacheService] 📡 HTTP response for url=\(urlString) received | size=\(data.count) bytes")
        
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
        
        // ULTRA-FAST: Optimize profile images for better performance
        let optimizedImage: UIImage
        if urlString.contains("profile-images") || urlString.contains("avatar") {
            // Don't resize profile images to avoid distortion - let them maintain natural aspect ratio
            optimizedImage = image
        } else {
            optimizedImage = image
        }
        
        // Calculate cost for the cache
        let cost = optimizedImage.jpegData(compressionQuality: 0.8)?.count ?? data.count
        
        // Cache the image
        await MainActor.run {
            // print("[ImageCacheService] 💾 Caching image & exit url=\(urlString)")
            self.cache.setObject(optimizedImage, forKey: urlString as NSString, cost: cost)
        }
        
        return optimizedImage
    }
    
    /// ULTRA-FAST: Batch preload images for better performance
    func batchPreloadImages(urls: [String]) {
        let newUrls = urls.filter { !preloadQueue.contains($0) && getImageSync(from: $0) == nil }
        
        if !newUrls.isEmpty {
            preloadQueue.formUnion(newUrls)
        }
    }
    
    /// Preload artwork for better performance
    func preloadArtwork(for urls: [String]) {
        for url in urls {
            if !preloadQueue.contains(url) && !isLoading(urlString: url) && getImageSync(from: url) == nil {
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
                            print("❌ [ImageCacheService] Failed to preload: \(url) - \(error)")
                        }
                        activePreloads -= 1
                    }
                }
                
                // Wait a bit before checking again
                try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
            }
        }
    }
    
    /// Clear the cache
    func clearCache() {
        cache.removeAllObjects()
        loadingTasks.removeAll()
        preloadQueue.removeAll()
        preloadTask?.cancel()
        preloadTask = nil
    }
    
    /// Get cache statistics
    func getCacheStats() -> (hits: Int, misses: Int) {
        return (cacheHits, cacheMisses)
    }
    
    // MARK: - SVG Support
    
    private func createImageFromSVG(_ svgString: String) -> UIImage? {
        // Basic SVG to UIImage conversion
        // This is a simplified implementation - you might want to use a proper SVG library
        let size = CGSize(width: 100, height: 100)
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        defer { UIGraphicsEndImageContext() }
        
        // Create a simple placeholder for SVG
        let rect = CGRect(origin: .zero, size: size)
        UIColor.systemGray.setFill()
        UIRectFill(rect)
        
        return UIGraphicsGetImageFromCurrentImageContext()
    }
}

// MARK: - ULTRA-FAST: Persistent Disk Cache for Profile Images

actor DiskImageCache {
    private let fileManager = FileManager.default
    private let cacheDirectory: URL
    
    init() {
        let documentsPath = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        cacheDirectory = documentsPath.appendingPathComponent("ImageCache")
        
        // Create cache directory if it doesn't exist
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }
    
    func getImage(for urlString: String) -> UIImage? {
        let filename = urlString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? urlString
        let fileURL = cacheDirectory.appendingPathComponent(filename)
        
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return UIImage(data: data)
    }
    
    func saveImage(_ image: UIImage, for urlString: String) {
        let filename = urlString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? urlString
        let fileURL = cacheDirectory.appendingPathComponent(filename)
        
        // Use higher quality for profile images to prevent distortion
        let compressionQuality: CGFloat = (urlString.contains("profile-images") || urlString.contains("avatar")) ? 0.9 : 0.8
        
        if let data = image.jpegData(compressionQuality: compressionQuality) {
            try? data.write(to: fileURL)
        }
    }
    
    func removeImage(for urlString: String) {
        let filename = urlString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? urlString
        let fileURL = cacheDirectory.appendingPathComponent(filename)
        try? fileManager.removeItem(at: fileURL)
    }
    
    func clearCache() {
        try? fileManager.removeItem(at: cacheDirectory)
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }
}

// MARK: - ULTRA-FAST: Image Optimization Extension

extension UIImage {
    func resized(to size: CGSize, quality: CGInterpolationQuality = .high) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in
            context.cgContext.interpolationQuality = quality
            self.draw(in: CGRect(origin: .zero, size: size))
        }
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
        
        // ULTRA-FAST: Check cache immediately when view is created
        if let urlString = urlString, !urlString.isEmpty {
            let cachedImage = ImageCacheService.shared.getImageSync(from: urlString)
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
            let cachedImage = ImageCacheService.shared.getImageSync(from: urlString)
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
        
        loadingTask = Task.detached(priority: .userInitiated) { // ULTRA-FAST: Higher priority for profile images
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
            let maxRetries = 1 // ULTRA-FAST: Reduced to 1 retry for faster performance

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
                        // ULTRA-FAST: Faster retry for better performance
                        let delay = Double(retryCount) * 0.1 // ULTRA-FAST: Reduced from 0.2 to 0.1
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
