import SwiftUI
import UIKit

@MainActor
class ArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false
    
    private let imageCache = NSCache<NSString, UIImage>()
    private let loadingStateManager = LoadingStateManager.shared
    
    init() {
        // Configure cache
        imageCache.countLimit = 100 // Store up to 100 images
        imageCache.totalCostLimit = 50 * 1024 * 1024 // 50MB limit
    }
    
    func loadArtwork(for song: Song) {
        // Reset state
        isLoading = false
        
        #if DEBUG
        print("🎨 [ArtworkLoader] Loading artwork for: \(song.title) – existingURL='\(song.albumArtUrl.prefix(80))'")
        #endif
        
        // Priority 1: Check cache first
        let cacheKey = song.albumArtUrl as NSString
        if let cached = imageCache.object(forKey: cacheKey) {
            self.image = cached
            return
        }
        
        // Priority 2: Try to load from valid HTTP URL
        if let url = song.artworkURL, url.absoluteString.hasPrefix("http") {
            loadFromURL(url, fallbackText: generateFallbackText(for: song))
            return
        }
        
        // NEW: If we don't have a usable HTTP artwork URL, attempt a lightweight iTunes Search lookup
        // using whatever metadata is available (artist + album preferred, else artist + title).
        if song.artworkURL == nil {
            let searchTerm: String = {
                if !song.artist.isEmpty && !song.album.isEmpty {
                    return "\(song.artist) \(song.album)"
                } else if !song.artist.isEmpty && !song.title.isEmpty {
                    return "\(song.artist) \(song.title)"
                } else if !song.title.isEmpty {
                    return song.title
                } else {
                    return song.artist
                }
            }()

            Task {
                if let remote = await fetchArtworkViaItunes(searchQuery: searchTerm),
                   let url = URL(string: remote) {
                    await MainActor.run {
                        self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                    }
                    return
                } else {
                    await MainActor.run {
                        self.generateLocalPlaceholder(text: self.generateFallbackText(for: song))
                    }
                    return
                }
            }
            return
        }
        
        // Priority 3: Generate local placeholder immediately
        generateLocalPlaceholder(text: generateFallbackText(for: song))
    }
    
    private func loadFromURL(_ url: URL, fallbackText: String) {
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
                    let cost = data.count
                    self.imageCache.setObject(image, forKey: url.absoluteString as NSString, cost: cost)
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
    
    private func generateFallbackText(for song: Song) -> String {
        // Use album name if available, otherwise song title, otherwise artist
        if !song.album.isEmpty {
            return String(song.album.prefix(2)).uppercased()
        } else if !song.title.isEmpty {
            return String(song.title.prefix(2)).uppercased()
        } else if !song.artist.isEmpty {
            return String(song.artist.prefix(2)).uppercased()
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
    
    // Method to preload artwork (useful for lists)
    func preloadArtwork(for songs: [Song]) {
        Task {
            for song in songs.prefix(10) { // Only preload first 10 to avoid memory issues
                if imageCache.object(forKey: song.albumArtUrl as NSString) == nil,
                   let url = song.artworkURL, url.absoluteString.hasPrefix("http") {
                    
                    do {
                        let (data, _) = try await URLSession.shared.data(from: url)
                        if let image = UIImage(data: data) {
                            await MainActor.run {
                                let cost = data.count
                                self.imageCache.setObject(image, forKey: url.absoluteString as NSString, cost: cost)
                            }
                        }
                    } catch {
                        // Silently fail for preloading
                        continue
                    }
                }
            }
        }
    }
    
    // Clear cache if needed
    func clearCache() {
        imageCache.removeAllObjects()
    }
    
    // MARK: - Lightweight fallback lookup (public API, no auth)
    private func fetchArtworkViaItunes(searchQuery: String) async -> String? {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        let urlString = "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=album&limit=1"
        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let first = results.first,
               let art100 = first["artworkUrl100"] as? String {
                return art100.replacingOccurrences(of: "100x100bb.jpg", with: "300x300bb.jpg")
            }
        } catch {
            print("⚠️ [ArtworkLoader] iTunes lookup failed: \(error)")
        }
        return nil
    }
}