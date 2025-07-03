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
        
        // ✅ ENHANCED: Better artwork URL validation and cross-user compatibility
        if let url = song.artworkURL, isValidCrossUserArtworkUrl(url.absoluteString) {
            loadFromURL(url, fallbackText: generateFallbackText(for: song))
            return
        }
        
        // ✅ ENHANCED: If artwork URL is user-specific or invalid, try platform-specific fallback
        if let platformArtworkUrl = generatePlatformArtworkUrl(for: song) {
            if let url = URL(string: platformArtworkUrl) {
                loadFromURL(url, fallbackText: generateFallbackText(for: song))
                return
            }
        }
        
        // Enhanced iTunes Search lookup with better search terms
        let searchTerm = generateOptimalSearchTerm(for: song)
        if !searchTerm.isEmpty {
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
        
        // Final fallback: Generate local placeholder immediately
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
    
    /// Check if artwork URL is cross-user compatible
    private func isValidCrossUserArtworkUrl(_ urlString: String) -> Bool {
        // Valid cross-user URLs
        if urlString.hasPrefix("https://i.scdn.co/image/") { return true } // Spotify CDN
        if urlString.hasPrefix("https://is") && urlString.contains("mzstatic.com") { return true } // Apple Music CDN
        if urlString.hasPrefix("https://coverartarchive.org/") { return true } // MusicBrainz Cover Art
        if urlString.hasPrefix("data:image/") { return true } // Data URLs (SVG placeholders)
        
        // Invalid user-specific URLs
        if urlString.hasPrefix("musicKit://") { return false }
        if urlString.contains("user-specific") { return false }
        
        // Generic HTTP/HTTPS URLs are probably fine
        return urlString.hasPrefix("http")
    }
    
    /// Generate platform-specific artwork URL as fallback
    private func generatePlatformArtworkUrl(for song: Song) -> String? {
        // Try Spotify CDN if we have Spotify ID
        if let spotifyId = song.spotifyId, !spotifyId.isEmpty {
            // Note: This would require Spotify Web API call to get actual artwork
            // For now, return nil to fall through to iTunes search
            return nil
        }
        
        // Try Apple Music CDN if we have Apple Music ID
        if let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty {
            // Note: This would require Apple Music API call to get actual artwork
            // For now, return nil to fall through to iTunes search
            return nil
        }
        
        return nil
    }
    
    /// Generate optimal search term for iTunes lookup
    private func generateOptimalSearchTerm(for song: Song) -> String {
        // Priority 1: Artist + Album (usually most accurate for artwork)
        if !song.artist.isEmpty && !song.album.isEmpty {
            return "\(song.artist) \(song.album)"
        }
        
        // Priority 2: Artist + Song Title
        if !song.artist.isEmpty && !song.title.isEmpty {
            return "\(song.artist) \(song.title)"
        }
        
        // Priority 3: Just album if available
        if !song.album.isEmpty {
            return song.album
        }
        
        // Priority 4: Just title
        if !song.title.isEmpty {
            return song.title
        }
        
        // Priority 5: Just artist
        if !song.artist.isEmpty {
            return song.artist
        }
        
        return ""
    }
    
    /// Enhanced iTunes artwork lookup with better error handling
    private func fetchArtworkViaItunes(searchQuery: String) async -> String? {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { 
            return nil 
        }
        
        let urlString = "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=album&limit=1"
        guard let url = URL(string: urlString) else { return nil }
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            // Check for valid HTTP response
            if let httpResponse = response as? HTTPURLResponse,
               httpResponse.statusCode != 200 {
                print("🎨 [ArtworkLoader] iTunes Search returned status: \(httpResponse.statusCode)")
                return nil
            }
            
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let first = results.first,
               let art100 = first["artworkUrl100"] as? String {
                
                // Upgrade to higher resolution
                let highResUrl = art100
                    .replacingOccurrences(of: "100x100bb.jpg", with: "500x500bb.jpg")
                    .replacingOccurrences(of: "100x100", with: "500x500")
                
                print("🎨 [ArtworkLoader] ✅ iTunes found artwork: \(highResUrl)")
                return highResUrl
            }
            
            print("🎨 [ArtworkLoader] ⚠️ iTunes Search: No results found for '\(query)'")
            return nil
            
        } catch {
            print("🎨 [ArtworkLoader] ❌ iTunes Search failed for '\(query)': \(error.localizedDescription)")
            return nil
        }
    }
}