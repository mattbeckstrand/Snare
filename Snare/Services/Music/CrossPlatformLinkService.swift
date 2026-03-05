import Foundation
import UIKit

/// Service for generating cross-platform links using ISRC lookup and database updates
@MainActor
class CrossPlatformLinkService {
    static let shared = CrossPlatformLinkService()
    
    private let spotifyService = SpotifyService.shared
    private let appleMusicService = AppleMusicService.shared
    private let profileService = ProfileService.shared
    private let musicService = MusicService.shared
    private let musicServiceManager = MusicServiceManager.shared
    
    private init() {}
    
    // MARK: - Region Detection
    
    /// Get the user's Apple Music region for constructing URLs
    /// - Returns: Country code (e.g., "us", "uk", "ca") for Apple Music URLs
    private func getAppleMusicRegion() -> String {
        // Try to get the user's current region
        if let regionCode = Locale.current.region?.identifier.lowercased() {
            return regionCode
        }
        
        // Fallback to US if we can't determine region
        return "us"
    }
    
    /// Gets the appropriate URL and platform name for a song based on the user's preferred platform
    func getSongLink(for song: Song) async -> (url: URL?, platformName: String) {

        // Get user's preferred platform
        let preferredPlatform = await getUserPreferredPlatform()
        let preferredPlatformName = preferredPlatform == .spotify ? "Spotify" : "Apple Music"

        
        // Ensure song has ISRC for cross-platform lookup (adds it once via Spotify if missing)
        let ensuredISRC = await ensureSongHasISRC(song)

        
        // Try to get the URL for the preferred platform
        if let url = await getSongURL(for: song, on: preferredPlatform, isrc: ensuredISRC) {

            return (url, preferredPlatformName)
        }
        
        // Fallback: try the other platform
        let fallbackPlatform: MusicServiceManager.MusicPlatform = preferredPlatform == .spotify ? .appleMusic : .spotify
        let fallbackPlatformName = fallbackPlatform == .spotify ? "Spotify" : "Apple Music"
        // print("[CrossPlatformLink] preferred failed, trying fallback platform=\(fallbackPlatformName)")
        if let url = await getSongURL(for: song, on: fallbackPlatform, isrc: ensuredISRC) {
            // print("[CrossPlatformLink] got URL on fallback platform=\(fallbackPlatformName) url=\(url.absoluteString)")
            return (url, fallbackPlatformName)
        }
        
        // Ultimate fallback: use any available ID
        let fallback = getFallbackSongLink(for: song)
        // print("[CrossPlatformLink] final fallback -> platform=\(fallback.platformName) url=\(String(describing: fallback.url?.absoluteString))")
        return fallback
    }
    
    /// Gets the appropriate URL and platform name for an album based on the user's preferred platform
    func getAlbumLink(for album: Album) async -> (url: URL?, platformName: String) {
        let preferredPlatform = await getUserPreferredPlatform()
        let preferredPlatformName = preferredPlatform == .spotify ? "Spotify" : "Apple Music"
        
        // Try to get the URL for the preferred platform
        if let url = await getAlbumURL(for: album, on: preferredPlatform) {
            return (url, preferredPlatformName)
        }
        
        // Fallback: try the other platform
        let fallbackPlatform: MusicServiceManager.MusicPlatform = preferredPlatform == .spotify ? .appleMusic : .spotify
        let fallbackPlatformName = fallbackPlatform == .spotify ? "Spotify" : "Apple Music"
        
        if let url = await getAlbumURL(for: album, on: fallbackPlatform) {
            return (url, fallbackPlatformName)
        }
        
        // Ultimate fallback: use any available ID
        return getFallbackAlbumLink(for: album)
    }
    
    // MARK: - Private Methods
    
    /// Ensures a song has an ISRC code, looking it up and storing it if necessary
    private func ensureSongHasISRC(_ song: Song) async -> String? {
        // If song already has ISRC, return it
        if let isrc = song.isrc, !isrc.isEmpty {
            return isrc
        }
        
        // Discover ISRC once via Spotify API
        // print("[CrossPlatformLink] ensureSongHasISRC: song has no ISRC, attempting fetch via ISRCService (Spotify)")
        if let foundISRC = await ISRCService.shared.fetchISRC(for: song) {
            // print("[CrossPlatformLink] ensureSongHasISRC: fetched ISRC=\(foundISRC)")
            // Persist asynchronously (no await on caller path)
            Task {
                try? await SupabaseService.shared.updateSongISRC(id: song.id, isrc: foundISRC)
            }
            return foundISRC
        }
        // print("[CrossPlatformLink] ensureSongHasISRC: fetch failed (no ISRC found)")
        
        return nil // Return nil if ISRC lookup failed
    }
    
    private func getUserPreferredPlatform() async -> MusicServiceManager.MusicPlatform {
        do {
            if let platform = try await profileService.getPrimaryMusicPlatform() {
                return platform.name.lowercased() == "spotify" ? .spotify : .appleMusic
            }
        } catch {
            // print("[CrossPlatformLink] getPrimaryMusicPlatform error: \(error)")
        }
        
        // Fallback: prefer the platform they're currently connected to
        if musicServiceManager.isConnected(to: .spotify) {
            return .spotify
        } else if musicServiceManager.isConnected(to: .appleMusic) {
            return .appleMusic
        }
        
        // Default fallback
        return .spotify
    }
    
    private func getSongURL(for song: Song, on platform: MusicServiceManager.MusicPlatform, isrc: String?) async -> URL? {
        // print("[CrossPlatformLink] getSongURL platform=\(platform == .spotify ? "Spotify" : "Apple Music") isrc=\(String(describing: isrc))")

        switch platform {
        case .spotify:
            // 1. Direct Spotify ID stored in database
            if let id = song.spotifyId {
                // print("[CrossPlatformLink] using direct Spotify id=\(id)")
                return getSpotifyURL(trackId: id)
            }
            // 2. Attempt to resolve catalog ID via Spotify Web API (user token required)
            if let resolvedId = await findSpotifyId(for: song) {
                // print("[CrossPlatformLink] resolved Spotify id via search=\(resolvedId)")
                Task { try? await SupabaseService.shared.updateSongSpotifyId(id: song.id, spotifyId: resolvedId) }
                return getSpotifyURL(trackId: resolvedId)
            }
            // 3. Fallback: open Spotify search for ISRC so user can still find the track
            if let code = isrc {
                // print("[CrossPlatformLink] Spotify fallback to ISRC search=\(code)")
                if let deep = URL(string: "spotify:search:isrc:\(code)") {
                    return deep
                }
                return URL(string: "https://open.spotify.com/search/isrc%3A\(code)")
            }
            // 4. Web search fallback using title+artist
            let q = urlEncodedQuery("\(song.title) \(song.artist)")
            return URL(string: "https://open.spotify.com/search/\(q)")
            
        case .appleMusic:
            // 1. Use stored Apple Music ID only if it's a valid numeric ID
            if let id = song.appleMusicId, id.range(of: "^\\d{7,12}$", options: .regularExpression) != nil {
                // print("[CrossPlatformLink] using direct Apple Music id=\(id)")
                let url = URL(string: "https://music.apple.com/\(getAppleMusicRegion())/song/\(id)")
    
                return url
            }
            
            // 2. Attempt to resolve catalog ID via Apple Music API (developer token)
            if let resolvedId = await findAppleMusicId(for: song) {
                // print("[CrossPlatformLink] resolved Apple Music id via search=\(resolvedId)")
                Task { try? await SupabaseService.shared.updateSongAppleMusicId(id: song.id, appleMusicId: resolvedId) }
                let direct = URL(string: "https://music.apple.com/\(getAppleMusicRegion())/song/\(resolvedId)")
    
                return direct
            }
            
            // 3. Fallback: open search results with ISRC so the user can still reach the track
            if let code = isrc {
                // print("[CrossPlatformLink] Apple Music fallback to ISRC search=\(code)")
                let reg = getAppleMusicRegion()
                let url = URL(string: "https://music.apple.com/\(reg)/search?term=\(code)")
    
                return url
            }
            // 4. Web search fallback using normalized title+artist when ISRC absent
            let q = urlEncodedQuery("\(normalizeTitle(song.title)) \(song.artist)")
            let reg = getAppleMusicRegion()
            return URL(string: "https://music.apple.com/\(reg)/search?term=\(q)")
        }
        
        // print("[CrossPlatformLink] getSongURL returning nil for platform=\(platform == .spotify ? "Spotify" : "Apple Music")")
        return nil
    }
    
    private func getAlbumURL(for album: Album, on platform: MusicServiceManager.MusicPlatform) async -> URL? {
        switch platform {
        case .spotify:
            if let spotifyId = album.spotifyId {
                return URL(string: "https://open.spotify.com/album/\(spotifyId)")
            }
            // Try to resolve via Spotify search
            do {
                let results = try await spotifyService.searchAlbums(query: "\(album.title) \(album.artist)", limit: 1)
                if let first = results.first, let sId = first.spotifyId {
                    return URL(string: "https://open.spotify.com/album/\(sId)")
                }
            } catch {
                print("[CrossPlatformLinkService] Spotify album search failed: \(error)")
            }
            
        case .appleMusic:
            if let appleMusicId = album.appleMusicId {
                return URL(string: "https://music.apple.com/\(getAppleMusicRegion())/album/\(appleMusicId)")
            }
            // Try to resolve via Apple Music search when authorized
            do {
                if await AppleMusicAuthService.shared.isAuthorized() {
                    let results = try await AppleMusicService.shared.searchAlbums(query: "\(album.title) \(album.artist)", limit: 10)
                    // Pick best match by normalized title + artist similarity
                    let normalizedTargetTitle = normalizeTitle(album.title).lowercased()
                    let normalizedTargetArtist = album.artist.lowercased()
                    let best = results.max { a, b in
                        let aTitle = normalizeTitle(a.title).lowercased()
                        let bTitle = normalizeTitle(b.title).lowercased()
                        let aScore = stringSimilarity(normalizedTargetTitle, aTitle) + stringSimilarity(normalizedTargetArtist, a.artist.lowercased())
                        let bScore = stringSimilarity(normalizedTargetTitle, bTitle) + stringSimilarity(normalizedTargetArtist, b.artist.lowercased())
                        return aScore < bScore
                    }
                    if let amId = best?.appleMusicId {
                        return URL(string: "https://music.apple.com/\(getAppleMusicRegion())/album/\(amId)")
                    }
                }
            } catch {
                print("[CrossPlatformLinkService] Apple Music album search failed: \(error)")
            }
            // Fallback to Apple Music web search by title + artist (no API token required)
            let q = urlEncodedQuery("\(album.title) \(album.artist)")
            return URL(string: "https://music.apple.com/\(getAppleMusicRegion())/search?term=\(q)&types=albums")
        }
        
        return nil
    }
    
    /// Find ISRC by searching Spotify (reuses logic from MusicServiceManager)
    private func findISRCViaSpotify(for song: Song) async -> String? {
        guard musicServiceManager.isConnected(to: .spotify) else { return nil }
        
        do {
            let searchQuery = "\(song.title) \(song.artist)"
            let spotifyResults = try await spotifyService.searchSongs(query: searchQuery, limit: 5)
            
            // Look for the best match using fuzzy matching
            for result in spotifyResults {
                if isGoodMatch(song: song, candidate: result), 
                   let isrc = result.isrc, !isrc.isEmpty {
        
                    return isrc
                }
            }
            
            return nil
            
        } catch {
            return nil
        }
    }
    
    private func findSpotifyId(for song: Song) async -> String? {
        guard musicServiceManager.isConnected(to: .spotify) else {
            // print("[CrossPlatformLink] findSpotifyId skipped: Spotify not connected")
            return nil
        }
        
        do {
            // If we have ISRC, try searching by that first
            if let isrc = song.isrc, !isrc.isEmpty {
                let isrcResults = try await spotifyService.searchSongs(query: isrc, limit: 1)
                if let match = isrcResults.first {
                    // print("[CrossPlatformLink] findSpotifyId matched by ISRC -> \(String(describing: match.spotifyId))")
                    return match.spotifyId
                }
                // print("[CrossPlatformLink] findSpotifyId: ISRC search returned 0 results")
            }
            
            // Fallback to title+artist search
            let searchQuery = "\(song.title) \(song.artist)"
            // print("[CrossPlatformLink] findSpotifyId query='\(searchQuery)'")
            let results = try await spotifyService.searchSongs(query: searchQuery, limit: 5)
            // print("[CrossPlatformLink] findSpotifyId: received \(results.count) results")
            
            // Look for the best match
            for result in results {
                if isGoodMatch(song: song, candidate: result) {
                    // print("[CrossPlatformLink] findSpotifyId good match -> \(String(describing: result.spotifyId)) title='\(result.title)' artist='\(result.artist)'")
                    return result.spotifyId
                }
            }
            // No good match; log top candidates with similarity
            let scored = results.map { candidate -> (String, String, Double, Double, String?) in
                let tSim = stringSimilarity(song.title.lowercased(), candidate.title.lowercased())
                let aSim = stringSimilarity(song.artist.lowercased(), candidate.artist.lowercased())
                return (candidate.title, candidate.artist, tSim, aSim, candidate.spotifyId)
            }
            let top = scored.sorted { ($0.2 + $0.3) > ($1.2 + $1.3) }.prefix(3)
            for (idx, item) in top.enumerated() {
                // print("[CrossPlatformLink] findSpotifyId no-match candidate#\(idx+1): title='\(item.0)' artist='\(item.1)' titleSim=\(String(format: "%.2f", item.2)) artistSim=\(String(format: "%.2f", item.3)) id=\(item.4 ?? "nil")")
            }
        } catch {
            // print("[CrossPlatformLink] findSpotifyId error: \(error)")
        }
        
        return nil
    }
    
    private func findAppleMusicId(for song: Song) async -> String? {

        do {
            // Try ISRC first if available
            if let isrc = song.isrc, !isrc.isEmpty {
                let results = try await appleMusicService.searchSongs(query: isrc, limit: 1)
                if let match = results.first {
                    // print("[CrossPlatformLink] findAppleMusicId matched by ISRC -> \(String(describing: match.appleMusicId))")
                    return match.appleMusicId
                }
                // print("[CrossPlatformLink] findAppleMusicId: ISRC search returned 0 results")
            }
            
            // Fallback to title+artist search with normalization and multiple queries
            let queries = buildNormalizedQueries(title: song.title, artist: song.artist)
            for query in queries {
                // print("[CrossPlatformLink] findAppleMusicId query='\(query)'")
                let results = try await appleMusicService.searchSongs(query: query, limit: 5)
                // print("[CrossPlatformLink] findAppleMusicId: received \(results.count) results")
                for result in results {
                    if isGoodMatch(song: song, candidate: result) {
                        // print("[CrossPlatformLink] findAppleMusicId good match -> \(String(describing: result.appleMusicId)) title='\(result.title)' artist='\(result.artist)'")
                        return result.appleMusicId
                    }
                }
                // No good match; log top candidates with similarity
                let scored = results.map { candidate -> (String, String, Double, Double, String?) in
                    let tSim = stringSimilarity(song.title.lowercased(), candidate.title.lowercased())
                    let aSim = stringSimilarity(song.artist.lowercased(), candidate.artist.lowercased())
                    return (candidate.title, candidate.artist, tSim, aSim, candidate.appleMusicId)
                }
                let top = scored.sorted { ($0.2 + $0.3) > ($1.2 + $1.3) }.prefix(3)
                for (idx, item) in top.enumerated() {
                    // print("[CrossPlatformLink] findAppleMusicId no-match candidate#\(idx+1): title='\(item.0)' artist='\(item.1)' titleSim=\(String(format: "%.2f", item.2)) artistSim=\(String(format: "%.2f", item.3)) id=\(item.4 ?? "nil")")
                }
            }

            // Album-based fallback: try finding track on the album if we know the album name
            if !song.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                do {
                    // print("[CrossPlatformLink] findAppleMusicId album fallback. album='\(song.album)' artist='\(song.artist)'")
                    let tracks = try await appleMusicService.getAlbumTracks(albumName: song.album, artistName: song.artist)
                    let normalizedTarget = normalizeForMatch(song.title)
                    // Prefer remaster if the original title mentions remaster
                    let prefersRemaster = song.title.lowercased().contains("remaster")
                    var best: Song?
                    for t in tracks {
                        let candidateNorm = normalizeForMatch(t.title)
                        if candidateNorm == normalizedTarget {
                            if best == nil { best = t }
                            if prefersRemaster && (t.title.lowercased().contains("remaster") || t.album.lowercased().contains("remaster")) {
                                best = t
                                break
                            }
                        }
                    }
                    if let best, let amId = best.appleMusicId {
                        // print("[CrossPlatformLink] findAppleMusicId album fallback matched id=\(amId) title='\(best.title)' album='\(best.album)'")
                        return amId
                    } else {
                        // print("[CrossPlatformLink] findAppleMusicId album fallback found no matching track")
                    }
                } catch {
                    // print("[CrossPlatformLink] findAppleMusicId album fallback error: \(error)")
                }
            }
        } catch {
            // print("[CrossPlatformLink] findAppleMusicId error: \(error)")
        }
        
        return nil
    }
    
    private func isGoodMatch(song: Song, candidate: Song) -> Bool {
        // First, compare normalized titles (strip qualifiers like remaster/live)
        let songNorm = normalizeForMatch(song.title)
        let candNorm = normalizeForMatch(candidate.title)
        let normTitleSim = stringSimilarity(songNorm, candNorm)
        let artistSimilarity = stringSimilarity(song.artist.lowercased(), candidate.artist.lowercased())
        if normTitleSim > 0.95 && artistSimilarity > 0.85 { return true }

        // Fallback to raw similarity thresholds
        let titleSimilarity = stringSimilarity(song.title.lowercased(), candidate.title.lowercased())
        return titleSimilarity > 0.8 && artistSimilarity > 0.7
    }
    
    private func stringSimilarity(_ s1: String, _ s2: String) -> Double {
        let longer = s1.count > s2.count ? s1 : s2
        let shorter = s1.count > s2.count ? s2 : s1
        
        if longer.isEmpty { return 1.0 }
        
        let editDistance = levenshteinDistance(longer, shorter)
        return (Double(longer.count) - Double(editDistance)) / Double(longer.count)
    }
    
    private func levenshteinDistance(_ s1: String, _ s2: String) -> Int {
        let s1Array = Array(s1)
        let s2Array = Array(s2)
        let s1Count = s1Array.count
        let s2Count = s2Array.count
        
        // Handle empty strings early to avoid invalid range errors (1...0)
        if s1Count == 0 { return s2Count }
        if s2Count == 0 { return s1Count }
        
        var matrix = Array(repeating: Array(repeating: 0, count: s2Count + 1), count: s1Count + 1)
        
        for i in 0...s1Count { matrix[i][0] = i }
        for j in 0...s2Count { matrix[0][j] = j }
        
        for i in 1...s1Count {
            for j in 1...s2Count {
                let cost = s1Array[i-1] == s2Array[j-1] ? 0 : 1
                matrix[i][j] = min(
                    matrix[i-1][j] + 1,      // deletion
                    matrix[i][j-1] + 1,      // insertion
                    matrix[i-1][j-1] + cost  // substitution
                )
            }
        }
        
        return matrix[s1Count][s2Count]
    }
    
    private func getSpotifyURL(trackId: String) -> URL? {
        // Try deep link first, fallback to web
        if let deepLink = URL(string: "spotify:track:\(trackId)"),
           UIApplication.shared.canOpenURL(deepLink) {
            return deepLink
        } else {
            return URL(string: "https://open.spotify.com/track/\(trackId)")
        }
    }
    
    // Normalize strings for matching by removing qualifiers such as remaster/live/parentheticals and excess punctuation
    private func normalizeForMatch(_ s: String) -> String {
        var t = s.lowercased()
        // Remove parenthetical/bracketed qualifiers
        t = t.replacingOccurrences(of: "\\([^\\)]*\\)", with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression)
        // Remove common suffixes after dash (e.g., " - 2016 Remaster")
        if let range = t.range(of: " - ") { t = String(t[..<range.lowerBound]) }
        // Remove words 'remaster', 'remastered', 'live'
        t = t.replacingOccurrences(of: "remaster", with: "")
        t = t.replacingOccurrences(of: "remastered", with: "")
        t = t.replacingOccurrences(of: "live", with: "")
        // Remove punctuation and extra spaces
        t = t.replacingOccurrences(of: "[^a-z0-9\\s]", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Query Normalization Helpers
    private func normalizeTitle(_ title: String) -> String {
        var t = title
        // Strip trailing version info after ' - '
        if let range = t.range(of: " - ") { t = String(t[..<range.lowerBound]) }
        // Remove bracketed content containing 'Remaster' or 'Remastered'
        t = t.replacingOccurrences(of: "\\s*\\([^\\)]*(?i)remaster[^\\)]*\\)", with: "", options: [.regularExpression])
        t = t.replacingOccurrences(of: "\\s*\\[[^\\]]*(?i)remaster[^\\]]*\\]", with: "", options: [.regularExpression])
        // Replace multiple spaces
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        // Remove censoring asterisks
        t = t.replacingOccurrences(of: "*", with: "")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private func buildNormalizedQueries(title: String, artist: String) -> [String] {
        let base = "\(title) \(artist)"
        let normalizedTitle = normalizeTitle(title)
        let normalized = "\(normalizedTitle) \(artist)"
        let quoted = "\"\(normalizedTitle)\" \(artist)"
        let artistOnly = artist
        // Preserve insertion order while removing duplicates
        var seen = Set<String>()
        let list = [base, normalized, quoted, artistOnly].filter { query in
            if query.trimmingCharacters(in: .whitespaces).isEmpty { return false }
            if seen.contains(query) { return false }
            seen.insert(query)
            return true
        }
        return list
    }
    
    private func urlEncodedQuery(_ s: String) -> String {
        let allowed = CharacterSet.urlQueryAllowed
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
    
    private func getFallbackSongLink(for song: Song) -> (url: URL?, platformName: String) {
        // Use any available ID
        if let spotifyId = song.spotifyId {
            return (getSpotifyURL(trackId: spotifyId), "Spotify")
        }
        if let appleMusicId = song.appleMusicId {
            return (URL(string: "https://music.apple.com/\(getAppleMusicRegion())/song/\(appleMusicId)"), "Apple Music")
        }
        // As a last resort, return Apple Music web search link by normalized title+artist
        let q = urlEncodedQuery("\(normalizeTitle(song.title)) \(song.artist)")
        let reg = getAppleMusicRegion()
        return (URL(string: "https://music.apple.com/\(reg)/search?term=\(q)"), "Apple Music")
    }
    
    private func getFallbackAlbumLink(for album: Album) -> (url: URL?, platformName: String) {
        if let spotifyId = album.spotifyId {
            return (URL(string: "https://open.spotify.com/album/\(spotifyId)"), "Spotify")
        }
        if let appleMusicId = album.appleMusicId {
            return (URL(string: "https://music.apple.com/\(getAppleMusicRegion())/album/\(appleMusicId)"), "Apple Music")
        }
        // As last resort, link to Apple Music web search for albums
        let q = urlEncodedQuery("\(album.title) \(album.artist)")
        return (URL(string: "https://music.apple.com/\(getAppleMusicRegion())/search?term=\(q)&types=albums"), "Apple Music")
    }
}