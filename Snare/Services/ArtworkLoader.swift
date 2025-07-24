import SwiftUI
import UIKit

@MainActor
class ArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading: Bool = false
    
    private let loadingStateManager = LoadingStateManager.shared
    
    func loadArtwork(for song: Song) {
        print("🎵 [ArtworkLoader] Loading artwork for: \(song.title) by \(song.artist)")
        print("🎵 [ArtworkLoader] albumArtUrl: '\(song.albumArtUrl)'")
        
        // Reset state
        image = nil // Clear previously shown image to avoid stale artwork
        isLoading = false
        
        // Priority 1: Check cache first
        if !song.albumArtUrl.isEmpty {
            if let cached = ImageCacheService.shared.getImage(from: song.albumArtUrl) {
                print("✅ [ArtworkLoader] Found cached image")
                self.image = cached
                return
            }
        }
        
        // Priority 2: Try to load from valid HTTP URL (skip user-specific URLs)
        if let url = song.artworkURL, 
           url.absoluteString.hasPrefix("http") && 
           !url.absoluteString.hasPrefix("musicKit://") {
            print("🌐 [ArtworkLoader] Loading from HTTP URL: \(url.absoluteString)")
            loadFromURL(url, fallbackText: generateFallbackText(for: song))
            return
        }
        
        // Priority 3: If albumArtUrl is empty or invalid, immediately try aggressive search
        if song.albumArtUrl.isEmpty || song.artworkURL == nil {
            print("🔍 [ArtworkLoader] albumArtUrl is empty or invalid, starting aggressive search")
            isLoading = true
            Task {
                await performAggressiveArtworkSearch(for: song)
            }
            return
        }
        
        // Priority 4: Try multiple iTunes Search strategies as final fallback
        print("🔍 [ArtworkLoader] Starting final fallback search")
        isLoading = true
        Task {
            await performAggressiveArtworkSearch(for: song)
        }
    }
    
    private func performAggressiveArtworkSearch(for song: Song) async {
        print("🔍 [ArtworkLoader] Starting aggressive search for: \(song.title) by \(song.artist)")
        print("🔍 [ArtworkLoader] Song details - Title: '\(song.title)', Artist: '\(song.artist)', Album: '\(song.album)'")
        
        // Strategy 1: Try with artist + album
        if !song.artist.isEmpty && !song.album.isEmpty {
            let searchTerm = "\(song.artist) \(song.album)"
            print("🔍 [ArtworkLoader] Strategy 1: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                print("✅ [ArtworkLoader] Found artwork with artist + album: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            } else {
                print("❌ [ArtworkLoader] No artwork found with artist + album")
            }
        }
        
        // Strategy 2: Try with artist + song title
        if !song.artist.isEmpty && !song.title.isEmpty {
            let searchTerm = "\(song.artist) \(song.title)"
            print("🔍 [ArtworkLoader] Strategy 2: Searching for '\(searchTerm)' (song)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                print("✅ [ArtworkLoader] Found artwork with artist + title: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            } else {
                print("❌ [ArtworkLoader] No artwork found with artist + title")
            }
        }
        
        // Strategy 3: Try with just song title
        if !song.title.isEmpty {
            let searchTerm = song.title
            print("🔍 [ArtworkLoader] Strategy 3: Searching for '\(searchTerm)' (song)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                print("✅ [ArtworkLoader] Found artwork with title only: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            } else {
                print("❌ [ArtworkLoader] No artwork found with title only")
            }
        }
        
        // Strategy 4: Try with just artist name
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            print("🔍 [ArtworkLoader] Strategy 4: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                print("✅ [ArtworkLoader] Found artwork with artist only: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            } else {
                print("❌ [ArtworkLoader] No artwork found with artist only")
            }
        }
        
        // Strategy 5: Try with album name only
        if !song.album.isEmpty {
            let searchTerm = song.album
            print("🔍 [ArtworkLoader] Strategy 5: Searching for '\(searchTerm)' (album)")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                print("✅ [ArtworkLoader] Found artwork with album only: \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            } else {
                print("❌ [ArtworkLoader] No artwork found with album only")
            }
        }
        
        // Strategy 6: Try with just the first word of the title (for songs with long titles)
        if !song.title.isEmpty {
            let words = song.title.components(separatedBy: " ")
            if words.count > 1, let firstWord = words.first, firstWord.count > 2 {
                let searchTerm = "\(song.artist) \(firstWord)"
                print("🔍 [ArtworkLoader] Strategy 6: Searching for '\(searchTerm)' (song)")
                let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
                if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                    print("✅ [ArtworkLoader] Found artwork with artist + first word: \(artworkUrl)")
                    await MainActor.run {
                        self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                    }
                    return
                } else {
                    print("❌ [ArtworkLoader] No artwork found with artist + first word")
                }
            }
        }
        
        // Strategy 7: Try with just the artist name and "album" entity (broader search)
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            print("🔍 [ArtworkLoader] Strategy 7: Searching for '\(searchTerm)' (album) - broader search")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "album")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                print("✅ [ArtworkLoader] Found artwork with artist only (album): \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            } else {
                print("❌ [ArtworkLoader] No artwork found with artist only (album)")
            }
        }
        
        // Strategy 8: Try with artist name and "song" entity (for single tracks)
        if !song.artist.isEmpty {
            let searchTerm = song.artist
            print("🔍 [ArtworkLoader] Strategy 8: Searching for '\(searchTerm)' (song) - single tracks")
            let artworkUrl = await ItunesArtworkService.shared.lookup(term: searchTerm, entity: "song")
            if !artworkUrl.isEmpty, let url = URL(string: artworkUrl) {
                print("✅ [ArtworkLoader] Found artwork with artist only (song): \(artworkUrl)")
                await MainActor.run {
                    self.loadFromURL(url, fallbackText: self.generateFallbackText(for: song))
                }
                return
            } else {
                print("❌ [ArtworkLoader] No artwork found with artist only (song)")
            }
        }
        
        // If all strategies fail, generate local placeholder
        print("❌ [ArtworkLoader] All strategies failed, generating placeholder")
        await MainActor.run {
            self.generateLocalPlaceholder(text: self.generateFallbackText(for: song))
        }
    }
    
    private func loadFromURL(_ url: URL, fallbackText: String) {
        print("📥 [ArtworkLoader] Loading image from URL: \(url.absoluteString)")
        isLoading = true
        
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                
                // Check if response is valid
                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode != 200 {
                    print("❌ [ArtworkLoader] HTTP error: \(httpResponse.statusCode)")
                    await generateLocalPlaceholder(text: fallbackText)
                    return
                }
                
                guard let image = UIImage(data: data) else {
                    print("❌ [ArtworkLoader] Failed to create image from data")
                    await generateLocalPlaceholder(text: fallbackText)
                    return
                }
                
                print("✅ [ArtworkLoader] Successfully loaded image from URL")
                await MainActor.run {
                    self.image = image
                    self.isLoading = false
                    // Cache the successfully loaded image
                    ImageCacheService.shared.cacheImage(image, for: url.absoluteString)
                }
                
            } catch {
                print("❌ [ArtworkLoader] Network error: \(error.localizedDescription)")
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
        print("🎨 [ArtworkLoader] Generating local placeholder with text: '\(text)'")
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
}