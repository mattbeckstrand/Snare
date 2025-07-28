import SwiftUI
import UIKit

@MainActor
class ArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false
    
    private let loadingStateManager = LoadingStateManager.shared

    // MARK: - Debug helper
    private func log(_ message: String) {
#if DEBUG
        print("🎨 [ArtworkLoader] " + message)
#endif
    }
    
    func loadArtwork(for song: Song) {

        log("🟢 loadArtwork called – title: \(song.title), artist: \(song.artist), album: \(song.album), albumArtUrl: \(song.albumArtUrl)")
        
        // Reset state
        image = nil // Clear previously shown image to avoid stale artwork
        isLoading = false
        
        // Priority 1: Check cache first
        if !song.albumArtUrl.isEmpty {
            if let cached = ImageCacheService.shared.getImage(from: song.albumArtUrl) {
                log("✅ Cache hit for URL: \(song.albumArtUrl)")
                self.image = cached
                return
            } else {
                log("ℹ️ Cache miss for URL: \(song.albumArtUrl)")
            }
        }
        
        // Priority 2: Try to load from valid HTTP URL (skip user-specific URLs)
        if let url = song.artworkURL, 
           url.absoluteString.hasPrefix("http") && 
           !url.absoluteString.hasPrefix("musicKit://") {
            log("🔗 Attempting direct URL load: \(url.absoluteString)")
            loadFromURL(url, fallbackText: generateFallbackText(for: song), retrySong: song)
            return
        }
        
        // Priority 3: If albumArtUrl is empty or invalid, immediately try aggressive search
        if song.albumArtUrl.isEmpty || song.artworkURL == nil {
            log("🚧 Falling back to aggressive artwork search (empty/invalid url)")
            isLoading = true
            Task {
                await performAggressiveArtworkSearch(for: song)
            }
            return
        }
        
        // Priority 4: Try multiple iTunes Search strategies as final fallback
        isLoading = true
        Task {
            log("🚧 Entering aggressive artwork search as final fallback")
            await performAggressiveArtworkSearch(for: song)
        }
    }
    
    private func performAggressiveArtworkSearch(for song: Song) async {

        log("🔍 performAggressiveArtworkSearch started for: \(song.artist) – \(song.title)")
        
        // Strategy 1: Try with artist + album
        if !song.artist.isEmpty && !song.album.isEmpty {
            let searchTerm = "\(song.artist) \(song.album)"
            log("➡️ Strategy 1 – artist+album: \(searchTerm)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                log("✅ Strategy 1 succeeded – URL: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            }
        }
        
        // Strategy 2: Try with artist + song title
        if !song.artist.isEmpty && !song.title.isEmpty {
            let searchTerm = "\(song.artist) \(song.title)"
            log("➡️ Strategy 2 – artist+title: \(searchTerm)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                log("✅ Strategy 2 succeeded – URL: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            }
        }
        
        // Strategy 3: Try with just song title
        if !song.title.isEmpty {
            let searchTerm = song.title
            log("➡️ Strategy 3 – title only: \(searchTerm)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                log("✅ Strategy 3 succeeded – URL: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            }
        }
        
        // Strategy 4: Try with just artist name
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            log("➡️ Strategy 4 – artist only (album entity): \(searchTerm)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                log("✅ Strategy 4 succeeded – URL: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            }
        }
        
        // Strategy 5: Try with album name only
        if !song.album.isEmpty {
            let searchTerm = song.album
            log("➡️ Strategy 5 – album only: \(searchTerm)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                log("✅ Strategy 5 succeeded – URL: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            }
        }
        
        // Strategy 6: Try with just the first word of the title (for songs with long titles)
        if !song.title.isEmpty {
            let words = song.title.components(separatedBy: " ")
            if words.count > 1, let firstWord = words.first, firstWord.count > 2 {
                let searchTerm = "\(song.artist) \(firstWord)"
                log("➡️ Strategy 6 – first word: \(searchTerm)")
                let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
                if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                    log("✅ Strategy 6 succeeded – URL: \(artworkUrl)")
                    await MainActor.run {
                        self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                    }
                    return
                }
            }
        }
        
        // Strategy 7: Try with just the artist name and "album" entity (broader search)
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            log("➡️ Strategy 7 – artist only (album entity): \(searchTerm)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                log("✅ Strategy 7 succeeded – URL: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            }
        }
        
        // Strategy 8: Try with artist name and "song" entity (for single tracks)
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            log("➡️ Strategy 8 – artist only (song entity): \(searchTerm)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                log("✅ Strategy 8 succeeded – URL: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            }
        }
        
        // If all strategies fail, generate local placeholder
        log("❌ All strategies failed – generating placeholder")
        await MainActor.run {
            self.generateLocalPlaceholder(text: self.generateFallbackText(for: song))
        }
    }
    
    // Attempt to load an image from a concrete URL.
    // If this fails (e.g. 404/403), optionally retry using the aggressive
    // iTunes search strategies. We only trigger the retry for the *initial*
    // attempt that came from `song.albumArtUrl`; follow-up attempts that
    // already originated from an aggressive search should not recurse.
    private func loadFromURL(_ url: URL,
                            fallbackText: String,
                            retrySong: Song? = nil) {
        
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)

                log("↪️ Received response for \(url.absoluteString)")
                
                // Check if response is valid
                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode != 200 {
                    log("⚠️ HTTP status \(httpResponse.statusCode) for URL: \(url.absoluteString)")
                    if let retrySong = retrySong {
                        log("🔁 Retry via aggressive search")
                        await performAggressiveArtworkSearch(for: retrySong)
                    } else {
                        log("📄 Falling back to placeholder after error")
                        await generateLocalPlaceholder(text: fallbackText)
                    }
                    return
                }
                
                guard let image = UIImage(data: data) else {
                    log("⚠️ Data could not be decoded into UIImage for URL: \(url.absoluteString)")
                    if let retrySong = retrySong {
                        await performAggressiveArtworkSearch(for: retrySong)
                    } else {
                        await generateLocalPlaceholder(text: fallbackText)
                    }
                    return
                }
                
                log("✅ Image load success for URL: \(url.absoluteString)")
                await MainActor.run {
                    self.image = image
                    self.isLoading = false
                    // Cache the successfully loaded image
                    ImageCacheService.shared.cacheImage(image, for: url.absoluteString)
                }
                
            } catch {
                log("❌ Network error for URL \(url.absoluteString): \(error.localizedDescription)")
                if let retrySong = retrySong {
                    log("🔁 Retry via aggressive search after error")
                    await performAggressiveArtworkSearch(for: retrySong)
                } else {
                    log("📄 Falling back to placeholder after error")
                    await generateLocalPlaceholder(text: fallbackText)
                }
            }
        }
    }
    
    private func generateLocalPlaceholder(text: String) async {
        log("📄 generateLocalPlaceholder async – text: \(text)")
        await MainActor.run {
            self.image = createPlaceholderImage(text: text)
            self.isLoading = false
        }
    }
    
    private func generateLocalPlaceholder(text: String) {
        log("📄 generateLocalPlaceholder – text: \(text)")
        self.image = createPlaceholderImage(text: text)
        self.isLoading = false
    }
    
    private func generateFallbackText(for song: Song) -> String {
#if DEBUG
        // Note: we'll log at the end once "result" is computed.
#endif
        // Use album name if available, otherwise song title, otherwise artist
        let result: String
        if !song.album.isEmpty {
            result = String(song.album.prefix(2)).uppercased()
        } else if !song.title.isEmpty {
            result = String(song.title.prefix(2)).uppercased()
        } else if !song.artist.isEmpty {
            result = String(song.artist.prefix(2)).uppercased()
        } else {
            result = "♪"
        }
#if DEBUG
        log("📝 Fallback text generated: \(result)")
#endif
        return result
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