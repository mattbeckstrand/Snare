import Foundation
import UIKit
import MusicKit

// Lightweight coalescing for in-flight resolution tasks
private actor ArtworkResolutionState {
    private var inFlightTasks: [String: Task<URL?, Never>] = [:]

    func task(for key: String) -> Task<URL?, Never>? {
        return inFlightTasks[key]
    }

    func setTask(_ task: Task<URL?, Never>?, for key: String) {
        inFlightTasks[key] = task
    }
}

final class ArtworkService {
    static let shared = ArtworkService()
    private init() {}

    // Simple in-memory cache for resolved URLs
    private let urlCache = NSCache<NSString, NSURL>()
    private let state = ArtworkResolutionState()

    // MARK: - Public API

    func resolveSongArtworkURL(_ song: Song, size: CGSize? = nil) async -> URL? {
        let key = makeKey(prefix: "song", parts: [song.artist, song.album, song.title], size: size)

        if let cached = urlCache.object(forKey: key as NSString) { return cached as URL }

        if let task = await state.task(for: key) {
            return await task.value
        }

        let task = Task<URL?, Never> { [weak self] in
            guard let self = self else { return nil }

            // 1) Direct/platform URL if provided
            if let direct = self.normalizedDirectUrl(from: song.albumArtUrl, size: size) {
                self.urlCache.setObject(direct as NSURL, forKey: key as NSString)
                return direct
            }

            // 2) iTunes lookup: artist + album
            if !song.artist.isEmpty && !song.album.isEmpty {
                let term = "\(song.artist) \(song.album)"
                if let url = await self.lookupItunes(term: term, entity: "album", expectedArtist: song.artist, size: size) {
                    self.urlCache.setObject(url as NSURL, forKey: key as NSString)
                    return url
                }
            }

            // 3) iTunes lookup: artist + title
            if !song.artist.isEmpty && !song.title.isEmpty {
                let term = "\(song.artist) \(song.title)"
                if let url = await self.lookupItunes(term: term, entity: "song", expectedArtist: song.artist, size: size) {
                    self.urlCache.setObject(url as NSURL, forKey: key as NSString)
                    return url
                }
            }

            return nil
        }

        await state.setTask(task, for: key)
        let result = await task.value
        await state.setTask(nil, for: key)
        return result
    }

    func resolveAlbumArtworkURL(albumName: String, artistName: String, existingUrl: String?, size: CGSize? = nil) async -> URL? {
        let key = makeKey(prefix: "album", parts: [artistName, albumName], size: size)

        if let cached = urlCache.object(forKey: key as NSString) { return cached as URL }

        if let task = await state.task(for: key) {
            return await task.value
        }

        let task = Task<URL?, Never> { [weak self] in
            guard let self = self else { return nil }

            // 1) Direct/platform URL if provided
            if let direct = self.normalizedDirectUrl(from: existingUrl, size: size) {
                self.urlCache.setObject(direct as NSURL, forKey: key as NSString)
                return direct
            }

            // 2) iTunes lookup: artist + album
            if !artistName.isEmpty && !albumName.isEmpty {
                let term = "\(artistName) \(albumName)"
                if let url = await self.lookupItunes(term: term, entity: "album", expectedArtist: artistName, size: size) {
                    self.urlCache.setObject(url as NSURL, forKey: key as NSString)
                    return url
                }
            }

            // 3) iTunes lookup: album only
            if !albumName.isEmpty {
                if let url = await self.lookupItunes(term: albumName, entity: "album", expectedArtist: artistName.isEmpty ? nil : artistName, size: size) {
                    self.urlCache.setObject(url as NSURL, forKey: key as NSString)
                    return url
                }
            }

            return nil
        }

        await state.setTask(task, for: key)
        let result = await task.value
        await state.setTask(nil, for: key)
        return result
    }

    func resolveArtistArtworkURL(artistName: String, existingUrl: String? = nil, size: CGSize? = nil) async -> URL? {
        // Bump key prefix to invalidate stale artist URL cache entries
        let key = makeKey(prefix: "artist_v2", parts: [artistName], size: size)
        print("ARTWORK DEBUG · resolveArtist START name='\(artistName)' size='\(size.map { "\($0.width)x\($0.height)" } ?? "<nil>")'")

        if let cached = urlCache.object(forKey: key as NSString) {
            print("ARTWORK DEBUG · resolveArtist: cache HIT for name='\(artistName)'")
            return cached as URL
        }

        if let task = await state.task(for: key) {
            return await task.value
        }

        let task = Task<URL?, Never> { [weak self] in
            guard let self = self else { return nil }

            // 1) Direct/platform URL if provided and valid
            if let direct = self.normalizedDirectUrl(from: existingUrl, size: size) {
                print("ARTWORK DEBUG · resolveArtist: using direct URL '")
                self.urlCache.setObject(direct as NSURL, forKey: key as NSString)
                return direct
            }

            // 2) Apple Music (MusicKit) artist lookup for official artist artwork
            if let amUrl = await self.lookupAppleMusicArtistArtwork(artistName: artistName, size: size) {
                print("ARTWORK DEBUG · resolveArtist: Apple Music matched for name='\(artistName)'")
                self.urlCache.setObject(amUrl as NSURL, forKey: key as NSString)
                return amUrl
            }

            // 3) Spotify public search (client-credentials) artist image
            if let spUrl = await self.lookupSpotifyArtistArtwork(artistName: artistName, size: size) {
                print("ARTWORK DEBUG · resolveArtist: Spotify matched for name='\(artistName)'")
                self.urlCache.setObject(spUrl as NSURL, forKey: key as NSString)
                return spUrl
            }

            // 4) iTunes lookup: prefer albums by artist to get a representative image
            if !artistName.isEmpty {
                if let url = await self.lookupItunes(term: artistName, entity: "album", expectedArtist: artistName, size: size) {
                    print("ARTWORK DEBUG · resolveArtist: iTunes matched for name='\(artistName)'")
                    self.urlCache.setObject(url as NSURL, forKey: key as NSString)
                    return url
                }
            }

            return nil
        }

        await state.setTask(task, for: key)
        let result = await task.value
        await state.setTask(nil, for: key)
        if result == nil {
            print("ARTWORK DEBUG · resolveArtist END name='\(artistName)' -> nil")
        } else {
            print("ARTWORK DEBUG · resolveArtist END name='\(artistName)' -> URL present")
        }
        return result
    }

    private func lookupAppleMusicArtistArtwork(artistName: String, size: CGSize?) async -> URL? {
        // Ensure MusicKit access is authorized before hitting catalog
        let isAuthorized = await AppleMusicAuthService.shared.isAuthorized()
        guard isAuthorized else { return nil }

        do {
            var request = MusicCatalogSearchRequest(term: artistName, types: [MusicKit.Artist.self])
            request.limit = 5
            let response = try await request.response()

            // Normalize for robust matching
            let normalize: (String) -> String = { str in
                let lowered = str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return lowered.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            }

            let target = normalize(artistName)
            let chosen = response.artists.first(where: { normalize($0.name) == target }) ?? response.artists.first
            guard let artist = chosen, let artwork = artist.artwork else { return nil }

            if let size = size {
                let w = max(1, Int(size.width))
                let h = max(1, Int(size.height))
                return artwork.url(width: w, height: h)
            }
            return artwork.url(width: 300, height: 300)
        } catch {
            print("ARTWORK DEBUG · Apple Music artist lookup error: \(error.localizedDescription) for name='\(artistName)'")
            return nil
        }
    }

    private func lookupSpotifyArtistArtwork(artistName: String, size: CGSize?) async -> URL? {
        // Uses user token if available; otherwise falls back to app token (client credentials)
        if let urlString = await SpotifyService.shared.fetchArtistImageUrl(artistName: artistName), !urlString.isEmpty {
            return URL(string: urlString)
        }
        return nil
    }

    @MainActor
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

    // MARK: - Helpers

    private func makeKey(prefix: String, parts: [String], size: CGSize?) -> String {
        let normalized = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.joined(separator: "|")
        if let size = size {
            return "artwork:\(prefix):\(normalized):\(Int(size.width))x\(Int(size.height))"
        }
        return "artwork:\(prefix):\(normalized)"
    }

    private func normalizedDirectUrl(from existing: String?, size: CGSize?) -> URL? {
        guard let existing = existing, !existing.isEmpty else { return nil }

        var urlString = existing

        if let size = size {
            let w = max(1, Int(size.width))
            let h = max(1, Int(size.height))
            if urlString.contains("{w}") || urlString.contains("{h}") {
                urlString = urlString.replacingOccurrences(of: "{w}", with: "\(w)")
                    .replacingOccurrences(of: "{h}", with: "\(h)")
            }
            if let range = urlString.range(of: #"\b\d{2,4}x\d{2,4}\b"#, options: .regularExpression) {
                urlString.replaceSubrange(range, with: "\(w)x\(h)")
            }
        }

        guard urlString.hasPrefix("http"), let url = URL(string: urlString) else { return nil }
        return url
    }

    private func lookupItunes(term: String, entity: String, expectedArtist: String?, size: CGSize?) async -> URL? {
        let urlString = await ItunesArtworkService.shared.lookup(term: term, entity: entity, expectedArtist: expectedArtist, limit: 10)
        guard !urlString.isEmpty else { return nil }
        if let size = size {
            let w = max(1, Int(size.width))
            let h = max(1, Int(size.height))
            var sized = urlString
            if let range = sized.range(of: #"\b\d{2,4}x\d{2,4}\b"#, options: .regularExpression) {
                sized.replaceSubrange(range, with: "\(w)x\(h)")
            }
            return URL(string: sized)
        }
        return URL(string: urlString)
    }
}


