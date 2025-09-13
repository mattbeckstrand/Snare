import SwiftUI
import Kingfisher

struct ArtworkView: View {
    let item: ArtworkItem
    @StateObject private var loader = ArtworkViewLoader()
    
    var body: some View {
        ZStack {
            if let image = loader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.1))
                    .overlay(
                        Group {
                            if loader.isLoading {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: item.placeholderIcon)
                                    .font(.system(size: 24))
                                    .foregroundColor(.gray)
                            }
                        }
                    )
            }
        }
        .onAppear {
            Task {
                await loader.load(item: item)
            }
        }
        .onChange(of: item) { newItem in
            Task {
                await loader.load(item: newItem)
            }
        }
    }
}

@MainActor
class ArtworkViewLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading = false
    
    private var currentItem: ArtworkItem?
    
    func load(item: ArtworkItem) async {
        guard item != currentItem else { return }
        self.currentItem = item
        self.image = nil
        self.isLoading = true
        
        let cache = KingfisherManager.shared.cache
        let cacheResult = await withCheckedContinuation { continuation in
            cache.retrieveImage(forKey: item.cacheKey) { result in
                continuation.resume(returning: result)
            }
        }
        
        if case .success(let result) = cacheResult, let cachedImage = result.image {
            self.image = cachedImage
            self.isLoading = false
            return
        }
        
        guard let url = await ArtworkService.shared.resolveArtworkURL(for: item, size: CGSize(width: 300, height: 300)) else {
            self.image = ArtworkService.shared.generatePlaceholder(for: item.placeholderText)
            self.isLoading = false
            return
        }
        
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let downloadedImage = UIImage(data: data) {
                self.image = downloadedImage
                try await cache.store(downloadedImage, forKey: item.cacheKey)
                try await cache.store(downloadedImage, forKey: url.absoluteString)
            } else {
                self.image = ArtworkService.shared.generatePlaceholder(for: item.placeholderText)
            }
        } catch {
            self.image = ArtworkService.shared.generatePlaceholder(for: item.placeholderText)
        }
        self.isLoading = false
    }
}

enum ArtworkItem: Hashable {
    case song(Song)
    case album(name: String, artist: String, url: String?)
    case artist(name: String, url: String?)
    case playlist(name: String, url: String?)
    
    var cacheKey: String {
        switch self {
        case .song(let song):
            if !song.album.isEmpty && !song.artist.isEmpty {
                return "artwork:album:\(song.artist)-\(song.album)"
            }
            return "artwork:song:\(song.artist)-\(song.title)"
        case .album(let name, let artist, _):
            return "artwork:album:\(artist)-\(name)"
        case .artist(let name, _):
            // Bump cache version to invalidate older, incorrect artist images
            return "artwork:artist:v2:\(name)"
        case .playlist(let name, _):
            return "artwork:playlist:\(name)"
        }
    }
    
    var placeholderText: String {
        switch self {
        case .song(let song):
            return String((song.album.isEmpty ? song.title : song.album).prefix(2)).uppercased()
        case .album(let name, _, _):
            return String(name.prefix(2)).uppercased()
        case .artist(let name, _):
            return String(name.prefix(2)).uppercased()
        case .playlist(let name, _):
            return String(name.prefix(2)).uppercased()
        }
    }

    var placeholderIcon: String {
        switch self {
        case .song, .album:
            return "music.note"
        case .artist:
            return "person.fill"
        case .playlist:
            return "music.note.list"
        }
    }
}

extension ArtworkService {
    func resolveArtworkURL(for item: ArtworkItem, size: CGSize? = nil) async -> URL? {
        switch item {
        case .song(let song):
            return await resolveSongArtworkURL(song, size: size)
        case .album(let name, let artist, let url):
            return await resolveAlbumArtworkURL(albumName: name, artistName: artist, existingUrl: url, size: size)
        case .artist(let name, let url):
            return await resolveArtistArtworkURL(artistName: name, existingUrl: url, size: size)
        case .playlist(_, let url):
            // Playlists usually have a direct URL, no complex lookup needed
            if let urlString = url, let directUrl = URL(string: urlString) {
                return directUrl
            }
            return nil
        }
    }
}

// Null coalescing for empty strings without defining a custom operator
extension Optional where Wrapped == String {
	func orNonEmpty(_ defaultValue: @autoclosure () -> String) -> String {
		if let value = self, !value.isEmpty { return value }
		return defaultValue()
	}
}
