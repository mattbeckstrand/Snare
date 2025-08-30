import SwiftUI
import UIKit
import Kingfisher

@MainActor
class ArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false
    @Published var currentSongId: UUID? = nil
    
    private let loadingStateManager = LoadingStateManager.shared
    private static var itunesLookupTimestamps: [String: Date] = [:]
    private static let itunesLookupDebounce: TimeInterval = 1.0
    private var currentToken: UUID?

    func loadArtwork(for song: Song) async {
        currentSongId = song.id
        isLoading = false
        let token = UUID()
        currentToken = token
        
        // Priority 1: Check Kingfisher cache first without clearing current image to avoid flicker on cache hits
        if !song.albumArtUrl.isEmpty, let url = URL(string: song.albumArtUrl) {
            let cache = KingfisherManager.shared.cache
            let cacheResult = await withCheckedContinuation { continuation in
                cache.retrieveImage(forKey: url.absoluteString) { result in
                    continuation.resume(returning: result)
                }
            }
            
            if case .success(let cacheResult) = cacheResult, let cached = cacheResult.image {
                self.image = cached
                // print("[ArtworkLoader] cache hit for url=\(url.absoluteString) size=\(cached.size)")
                return
            }
        }
        
        // No cache hit; clear to avoid showing stale image while we fetch/resolve
        image = nil

        // Priority 2: Try to load from valid HTTP URL (skip user-specific URLs)
        if let url = song.artworkURL, 
           url.absoluteString.hasPrefix("http") && 
           !url.absoluteString.hasPrefix("musicKit://") {
            // print("[ArtworkLoader] loading from concrete URL=\(url.absoluteString)")
            loadFromURL(url, fallbackText: generateFallbackText(for: song), retrySong: song, token: token)
            return
        }
        
        // Priority 3: If albumArtUrl is empty or invalid, immediately try aggressive search
        if song.albumArtUrl.isEmpty || song.artworkURL == nil {
            isLoading = true
            // print("[ArtworkLoader] aggressive search: missing or invalid artwork url")
            await performAggressiveArtworkSearch(for: song, token: token)
            return
        }
        
        // Priority 4: Try multiple iTunes Search strategies as final fallback
        isLoading = true
        // print("[ArtworkLoader] aggressive search: fallback strategies")
        await performAggressiveArtworkSearch(for: song, token: token)
    }
    
    private func performAggressiveArtworkSearch(for song: Song, token: UUID) async {

        
        // Strategy 1: Try with artist + album
        if !song.artist.isEmpty && !song.album.isEmpty {
            let searchTerm = "\(song.artist) \(song.album)"
            let artworkUrl = await throttledItunesLookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                }
                // print("[ArtworkLoader] found artwork via iTunes album search term='\(searchTerm)' url=\(artworkUrl)")
                return
            }
        }
        
        // Strategy 2: Try with artist + song title
        if !song.artist.isEmpty && !song.title.isEmpty {
            let searchTerm = "\(song.artist) \(song.title)"
            let artworkUrl = await throttledItunesLookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                }
                // print("[ArtworkLoader] found artwork via iTunes song search term='\(searchTerm)' url=\(artworkUrl)")
                return
            }
        }
        
        // Strategy 3: Try with just song title
        if !song.title.isEmpty {
            let searchTerm = song.title
            let artworkUrl = await throttledItunesLookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                }
                // print("[ArtworkLoader] found artwork via iTunes first-word song search term='\(searchTerm)' url=\(artworkUrl)")
                return
            }
        }
        
        // Strategy 4: Try with just artist name
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            let artworkUrl = await throttledItunesLookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                }
                // print("[ArtworkLoader] found artwork via iTunes artist album search term='\(searchTerm)' url=\(artworkUrl)")
                return
            }
        }
        
        // Strategy 5: Try with album name only
        if !song.album.isEmpty {
            let searchTerm = song.album
            let artworkUrl = await throttledItunesLookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                }
                return
            }
        }
        
        // Strategy 6: Try with just the first word of the title (for songs with long titles)
        if !song.title.isEmpty {
            let words = song.title.components(separatedBy: " ")
            if words.count > 1, let firstWord = words.first, firstWord.count > 2 {
                let searchTerm = "\(song.artist) \(firstWord)"
                let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
                if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                    await MainActor.run {
                        self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                    }
                    return
                }
            }
        }
        
        // Strategy 7: Try with just the artist name and "album" entity (broader search)
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                }
                return
            }
        }
        
        // Strategy 8: Try with artist name and "song" entity (for single tracks)
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            let artworkUrl = await throttledItunesLookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song), retrySong: song, token: token)
                }
                // print("[ArtworkLoader] found artwork via iTunes artist song search term='\(searchTerm)' url=\(artworkUrl)")
                return
            }
        }
        
        // If all strategies fail, generate local placeholder
        await MainActor.run {
            // print("[ArtworkLoader] generating local placeholder")
            if token == self.currentToken {
                self.generateLocalPlaceholder(text: self.generateFallbackText(for: song))
            }
        }
    }
    
    // Attempt to load an image from a concrete URL.
    // If this fails (e.g. 404/403), optionally retry using the aggressive
    // iTunes search strategies. We only trigger the retry for the *initial*
    // attempt that came from `song.albumArtUrl`; follow-up attempts that
    // already originated from an aggressive search should not recurse.
    private func loadFromURL(_ url: URL,
                            fallbackText: String,
                            retrySong: Song? = nil,
                            token: UUID) {
        
        Task {
            do {
                // Add timeout protection to prevent hangs
                let (data, response) = try await withTimeout(seconds: 5.0) {
                    try await URLSession.shared.data(from: url)
                }

                
                // Check if response is valid
                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode != 200 {
                    if let retrySong = retrySong {
                        // print("[ArtworkLoader] HTTP \(httpResponse.statusCode) for url=\(url.absoluteString). Retrying aggressive search…")
                        await performAggressiveArtworkSearch(for: retrySong, token: token)
                    } else {
                        if token == self.currentToken { await generateLocalPlaceholder(text: fallbackText) }
                    }
                    return
                }
                
                guard let image = UIImage(data: data) else {
                    if let retrySong = retrySong {
                        // print("[ArtworkLoader] Invalid image data at url=\(url.absoluteString). Retrying aggressive search…")
                        await performAggressiveArtworkSearch(for: retrySong, token: token)
                    } else {
                        if token == self.currentToken { await generateLocalPlaceholder(text: fallbackText) }
                    }
                    return
                }
                
                await MainActor.run {
                    if token == self.currentToken {
                        self.image = image
                        self.isLoading = false
                    }
                    // Cache the successfully loaded image in Kingfisher under dual keys if enabled
                    let cache = KingfisherManager.shared.cache
                    cache.store(image, forKey: url.absoluteString)
                    if PerformanceFeatures.enableArtworkDualCacheKeys {
                        let canonicalKey = self.canonicalArtworkKey(for: retrySong)
                        if !canonicalKey.isEmpty { cache.store(image, forKey: canonicalKey) }
                    }
                }
                // print("[ArtworkLoader] loaded image size=\(image.size) from url=\(url.absoluteString)")
                
            } catch {
                if let retrySong = retrySong {
                    // print("[ArtworkLoader] network error for url=\(url.absoluteString): \(error). Retrying aggressive search…")
                    await performAggressiveArtworkSearch(for: retrySong, token: token)
                } else {
                    if token == self.currentToken { await generateLocalPlaceholder(text: fallbackText) }
                }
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

    private func canonicalArtworkKey(for song: Song?) -> String {
        guard let s = song else { return "" }
        // Prefer album+artist key; fallback to title+artist
        if !s.album.isEmpty && !s.artist.isEmpty {
            return "artwork:album:\(s.artist)-\(s.album)"
        }
        if !s.title.isEmpty && !s.artist.isEmpty {
            return "artwork:song:\(s.artist)-\(s.title)"
        }
        return ""
    }

    private func throttledItunesLookup(term: String, entity: String) async -> String {
        guard PerformanceFeatures.enableItunesLookupThrottle else {
            return await ItunesArtworkService.shared.lookup(term: term, entity: entity)
        }
        let key = "\(entity):\(term.lowercased())"
        let now = Date()
        if let last = ArtworkLoader.itunesLookupTimestamps[key], now.timeIntervalSince(last) < ArtworkLoader.itunesLookupDebounce {
            // Throttle: skip repeated lookups within debounce window
            return ""
        }
        ArtworkLoader.itunesLookupTimestamps[key] = now
        return await ItunesArtworkService.shared.lookup(term: term, entity: entity)
    }
}