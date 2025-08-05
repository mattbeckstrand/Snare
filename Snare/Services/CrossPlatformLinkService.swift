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
    
    /// Gets the appropriate URL and platform name for a song based on the user's preferred platform
    func getSongLink(for song: Song) async -> (url: URL?, platformName: String) {
        // Get user's preferred platform
        let preferredPlatform = await getUserPreferredPlatform()
        let preferredPlatformName = preferredPlatform == .spotify ? "Spotify" : "Apple Music"
        
        // Ensure song has ISRC for cross-platform lookup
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
        
        // Try to find ISRC via Spotify search
        if let foundISRC = await findISRCViaSpotify(for: song) {
            // Update the database with the found ISRC
            do {
                try await musicService.updateSongISRC(songId: song.id, isrc: foundISRC)
                return foundISRC
            } catch {
                print("❌ Failed to update song ISRC in database: \(error)")
            }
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
        switch platform {
        case .spotify:
            // If song already has Spotify ID, use it
            if let spotifyId = song.spotifyId {
                return getSpotifyURL(trackId: spotifyId)
            }
            
            // Try to find Spotify ID using ISRC or search
            if let spotifyId = await findSpotifyId(for: song) {
                return getSpotifyURL(trackId: spotifyId)
            }
            
        case .appleMusic:
            // If song already has Apple Music ID, use it
            if let appleMusicId = song.appleMusicId {
                return URL(string: "https://music.apple.com/us/song/\(appleMusicId)")
            }
            
            // Try to find Apple Music ID using ISRC or search
            if let appleMusicId = await findAppleMusicId(for: song) {
                return URL(string: "https://music.apple.com/us/song/\(appleMusicId)")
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
                return URL(string: "https://music.apple.com/us/album/\(appleMusicId)")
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
        guard musicServiceManager.isConnected(to: .appleMusic) else { return nil }
        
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
            return (URL(string: "https://music.apple.com/us/song/\(appleMusicId)"), "Apple Music")
        }
        return (nil, "Music App")
    }
    
    private func getFallbackAlbumLink(for album: Album) -> (url: URL?, platformName: String) {
        if let spotifyId = album.spotifyId {
            return (URL(string: "https://open.spotify.com/album/\(spotifyId)"), "Spotify")
        }
        if let appleMusicId = album.appleMusicId {
            return (URL(string: "https://music.apple.com/us/album/\(appleMusicId)"), "Apple Music")
        }
        return (nil, "Music App")
    }
}