import Foundation
import UIKit

@MainActor
final class ArtworkService {
    static let shared = ArtworkService()
    private init() {}

    // MARK: - Public API

    func resolveSongArtworkURL(_ song: Song) async -> URL? {
        // 1) Direct URL if valid http(s)
        if let url = song.artworkURL, url.absoluteString.hasPrefix("http") {
            return url
        }

        // 2) Best-effort iTunes lookup with minimal strategies
        if !song.artist.isEmpty && !song.album.isEmpty {
            let term = "\(song.artist) \(song.album)"
            let urlString = await ItunesArtworkService.shared.lookup(term: term, entity: "album")
            if let url = URL(string: urlString), !urlString.isEmpty { return url }
        }

        if !song.artist.isEmpty && !song.title.isEmpty {
            let term = "\(song.artist) \(song.title)"
            let urlString = await ItunesArtworkService.shared.lookup(term: term, entity: "song")
            if let url = URL(string: urlString), !urlString.isEmpty { return url }
        }

        return nil
    }

    func resolveAlbumArtworkURL(albumName: String, artistName: String, existingUrl: String?) async -> URL? {
        // 1) Direct URL if provided
        if let existing = existingUrl, !existing.isEmpty, let url = URL(string: existing), url.absoluteString.hasPrefix("http") {
            return url
        }

        // 2) iTunes lookup: artist + album
        if !artistName.isEmpty && !albumName.isEmpty {
            let term = "\(artistName) \(albumName)"
            let urlString = await ItunesArtworkService.shared.lookup(term: term, entity: "album")
            if let url = URL(string: urlString), !urlString.isEmpty { return url }
        }

        // 3) iTunes lookup: album only
        if !albumName.isEmpty {
            let urlString = await ItunesArtworkService.shared.lookup(term: albumName, entity: "album")
            if let url = URL(string: urlString), !urlString.isEmpty { return url }
        }

        return nil
    }

    func resolveArtistArtworkURL(artistName: String, existingUrl: String? = nil) async -> URL? {
        // 1) Direct URL if provided and valid
        if let existing = existingUrl, !existing.isEmpty, let url = URL(string: existing), url.absoluteString.hasPrefix("http") {
            return url
        }

        // 2) iTunes lookup: prefer albums by artist to get a representative image
        if !artistName.isEmpty {
            let urlString = await ItunesArtworkService.shared.lookup(term: artistName, entity: "album")
            if let url = URL(string: urlString), !urlString.isEmpty { return url }
        }

        return nil
    }

    func generatePlaceholder(for text: String) -> UIImage {
        let size = CGSize(width: 300, height: 300)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let colors = [
                UIColor(red: 0.31, green: 0.27, blue: 0.90, alpha: 1.0),
                UIColor(red: 0.49, green: 0.23, blue: 0.93, alpha: 1.0),
                UIColor(red: 0.86, green: 0.16, blue: 0.47, alpha: 1.0),
                UIColor(red: 0.86, green: 0.15, blue: 0.15, alpha: 1.0),
                UIColor(red: 0.92, green: 0.35, blue: 0.05, alpha: 1.0),
                UIColor(red: 0.02, green: 0.59, blue: 0.41, alpha: 1.0),
                UIColor(red: 0.03, green: 0.57, blue: 0.70, alpha: 1.0),
                UIColor(red: 0.11, green: 0.31, blue: 0.85, alpha: 1.0)
            ]
            let backgroundColor = colors.randomElement() ?? colors[0]
            backgroundColor.setFill()
            context.fill(CGRect(origin: .zero, size: size))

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


