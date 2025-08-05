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
        let _ = await ensureSongHasISRC(song)
        
        // Try to get the URL for the preferred platform
        if let url = await getSongURL(for: song, on: preferredPlatform) {
            return (url, preferredPlatformName)
        }
        
        // Fallback: try the other platform
        let fallbackPlatform: MusicServiceManager.MusicPlatform = preferredPlatform == .spotify ? .appleMusic : .spotify
        let fallbackPlatformName = fallbackPlatform == .spotify ? "Spotify" : "Apple Music"
        
        if let url = await getSongURL(for: song, on: fallbackPlatform) {
            return (url, fallbackPlatformName)
        }
        
        // Ultimate fallback: use any available ID
        return getFallbackSongLink(for: song)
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
        if let foundISRC = await ISRCService.shared.fetchISRC(for: song) {
            // Persist asynchronously (no await on caller path)
            Task {
                try? await SupabaseService.shared.updateSongISRC(id: song.id, isrc: foundISRC)
            }
            return foundISRC
        }
        
        return nil // Return nil if ISRC lookup failed
    }
    
    private func getUserPreferredPlatform() async -> MusicServiceManager.MusicPlatform {
        do {
            if let platform = try await profileService.getPrimaryMusicPlatform() {
                return platform.name.lowercased() == "spotify" ? .spotify : .appleMusic
            }
        } catch {
            print("Failed to get user's preferred platform: \(error)")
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
    
    private func getSongURL(for song: Song, on platform: MusicServiceManager.MusicPlatform) async -> URL? {
        // Always make sure we have ISRC first
        let isrc = await ensureSongHasISRC(song)

        switch platform {
        case .spotify:
            // 1. Direct Spotify ID stored in database
            if let id = song.spotifyId {
                return getSpotifyURL(trackId: id)
            }
            // 2. Attempt to resolve catalog ID via Spotify Web API (user token required)
            if let resolvedId = await findSpotifyId(for: song) {
                return getSpotifyURL(trackId: resolvedId)
            }
            // 3. Fallback: open Spotify search for ISRC so user can still find the track
            if let code = isrc {
                if let deep = URL(string: "spotify:search:isrc:\(code)") {
                    return deep
                }
                return URL(string: "https://open.spotify.com/search/isrc%3A\(code)")
            }
            
        case .appleMusic:
            // 1. Use stored Apple Music ID only if it's a valid numeric ID
            if let id = song.appleMusicId, id.range(of: "^\\d{7,12}$", options: .regularExpression) != nil {
                let url = URL(string: "https://music.apple.com/\(getAppleMusicRegion())/song/\(id)")
                print("🍎 Using stored Apple Music ID: \(url?.absoluteString ?? "nil") for song \(song.title)")
                return url
            }
            
            // 2. Attempt to resolve catalog ID via Apple Music API (developer token)
            if let resolvedId = await findAppleMusicId(for: song) {
                let direct = URL(string: "https://music.apple.com/\(getAppleMusicRegion())/song/\(resolvedId)")
                print("🍎 Resolved Apple Music ID via API: \(direct?.absoluteString ?? "nil") for song \(song.title)")
                return direct
            }
            
            // 3. Fallback: open search results with ISRC so the user can still reach the track
            if let code = isrc {
                let reg = getAppleMusicRegion()
                let url = URL(string: "https://music.apple.com/\(reg)/search?term=\(code)")
                print("🔍 Using ISRC search results link: \(url?.absoluteString ?? "nil") for song \(song.title)")
                return url
            }
        }
        
        return nil
    }
    
    private func getAlbumURL(for album: Album, on platform: MusicServiceManager.MusicPlatform) async -> URL? {
        switch platform {
        case .spotify:
            if let spotifyId = album.spotifyId {
                return URL(string: "https://open.spotify.com/album/\(spotifyId)")
            }
            // Could add album search here if needed
            
        case .appleMusic:
            if let appleMusicId = album.appleMusicId {
                return URL(string: "https://music.apple.com/\(getAppleMusicRegion())/album/\(appleMusicId)")
            }
            // Could add album search here if needed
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
                    print("✅ Found ISRC via Spotify: \(isrc)")
                    return isrc
                }
            }
            
            return nil
            
        } catch {
            print("❌ Spotify ISRC lookup failed: \(error)")
            return nil
        }
    }
    
    private func findSpotifyId(for song: Song) async -> String? {
        guard musicServiceManager.isConnected(to: .spotify) else { return nil }
        
        do {
            // If we have ISRC, try searching by that first
            if let isrc = song.isrc, !isrc.isEmpty {
                let isrcResults = try await spotifyService.searchSongs(query: isrc, limit: 1)
                if let match = isrcResults.first {
                    return match.spotifyId
                }
            }
            
            // Fallback to title+artist search
            let searchQuery = "\(song.title) \(song.artist)"
            let results = try await spotifyService.searchSongs(query: searchQuery, limit: 5)
            
            // Look for the best match
            for result in results {
                if isGoodMatch(song: song, candidate: result) {
                    return result.spotifyId
                }
            }
        } catch {
            print("Failed to search Spotify for song: \(error)")
        }
        
        return nil
    }
    
    private func findAppleMusicId(for song: Song) async -> String? {

        do {
            // Try ISRC first if available
            if let isrc = song.isrc, !isrc.isEmpty {
                let results = try await appleMusicService.searchSongs(query: isrc, limit: 1)
                if let match = results.first {
                    return match.appleMusicId
                }
            }
            
            // Fallback to title+artist search
            let searchQuery = "\(song.title) \(song.artist)"
            let results = try await appleMusicService.searchSongs(query: searchQuery, limit: 5)
            
            for result in results {
                if isGoodMatch(song: song, candidate: result) {
                    return result.appleMusicId
                }
            }
        } catch {
            print("Failed to search Apple Music for song: \(error)")
        }
        
        return nil
    }
    
    private func isGoodMatch(song: Song, candidate: Song) -> Bool {
        let titleSimilarity = stringSimilarity(song.title.lowercased(), candidate.title.lowercased())
        let artistSimilarity = stringSimilarity(song.artist.lowercased(), candidate.artist.lowercased())
        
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
    
    private func getFallbackSongLink(for song: Song) -> (url: URL?, platformName: String) {
        // Use any available ID
        if let spotifyId = song.spotifyId {
            return (getSpotifyURL(trackId: spotifyId), "Spotify")
        }
        if let appleMusicId = song.appleMusicId {
            return (URL(string: "https://music.apple.com/\(getAppleMusicRegion())/song/\(appleMusicId)"), "Apple Music")
        }
        return (nil, "Music App")
    }
    
    private func getFallbackAlbumLink(for album: Album) -> (url: URL?, platformName: String) {
        if let spotifyId = album.spotifyId {
            return (URL(string: "https://open.spotify.com/album/\(spotifyId)"), "Spotify")
        }
        if let appleMusicId = album.appleMusicId {
            return (URL(string: "https://music.apple.com/\(getAppleMusicRegion())/album/\(appleMusicId)"), "Apple Music")
        }
        return (nil, "Music App")
    }
}