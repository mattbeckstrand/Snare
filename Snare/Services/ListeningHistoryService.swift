import Foundation
import Combine
import MusicKit

// Add notification name extension
extension Notification.Name {
    static let listeningHistorySynced = Notification.Name("listeningHistorySynced")
}

@MainActor
final class ListeningHistoryService {
    static let shared = ListeningHistoryService()
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private let spotifyService = SpotifyService.shared
    private let dateFormatter = ISO8601DateFormatter()
    
    // TODO: Replace these with your actual UUIDs from the music_platforms table
    private let appleMusicPlatformId = "245d86e8-4d9a-4e6b-8c6c-551b3830f4af"
    private let spotifyPlatformId = "b715612c-4085-45a6-9894-83c77448d6e5"
    
    private init() {
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Load last sync timestamp from UserDefaults
        if let timestamp = UserDefaults.standard.object(forKey: "lastSyncTimestamp") as? Date {
            lastSyncTimestamp = timestamp
        }
    }
    
    // Sync both Spotify and Apple Music history
    func syncAllPlatforms() async {
        let platformAuth = MusicPlatformAuthViewModel.shared
        if platformAuth.isAppleMusicAuthorized {
            do {
                try await self.syncAppleMusicHistory()
            } catch {
                print("[ListeningHistoryService] Apple Music sync failed: \(error)")
            }
        } else if platformAuth.isSpotifyAuthorized {
            do {
                try await self.syncSpotifyHistory()
            } catch {
                print("[ListeningHistoryService] Spotify sync failed: \(error)")
            }
        } else {
            print("[ListeningHistoryService] No music platform is authorized. Skipping sync.")
        }
        // Do NOT overwrite lastSyncTimestamp here. It is set in the per-platform syncs using the latest playedAt.
        NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
    }
    
    // --- Apple Music Heuristic Deduplication ---
    private let lastSeenAppleMusicSongIDsKey = "lastSeenAppleMusicSongIDs"
    private let lastSeenAppleMusicSongKey = "lastSeenAppleMusicSong"
    
    struct LastSeenSong: Codable {
        let songId: String
        let playedAt: Date
    }
    
    private func getLastSeenAppleMusicSong() -> LastSeenSong? {
        if let data = UserDefaults.standard.data(forKey: lastSeenAppleMusicSongKey),
           let lastSeen = try? JSONDecoder().decode(LastSeenSong.self, from: data) {
            return lastSeen
        }
        return nil
    }
    private func setLastSeenAppleMusicSong(_ song: Song) {
        guard let playedAt = song.playedAt, let songId = song.appleMusicId else { return }
        let lastSeen = LastSeenSong(songId: songId, playedAt: playedAt)
        if let data = try? JSONEncoder().encode(lastSeen) {
            UserDefaults.standard.set(data, forKey: lastSeenAppleMusicSongKey)
        }
    }
    func resetAppleMusicHeuristicCache() {
        UserDefaults.standard.removeObject(forKey: lastSeenAppleMusicSongIDsKey)
        print("[ListeningHistoryService] Apple Music heuristic cache reset.")
    }

    /// Sync Apple Music listening history using heuristics
    func syncAppleMusicHistory() async throws {
        print("[ListeningHistoryService] Starting syncAppleMusicHistory (last seen song logic)")
        let status = await MusicAuthorization.currentStatus
        if status != .authorized {
            let newStatus = await MusicAuthorization.request()
            if newStatus != .authorized {
                print("[syncAppleMusicHistory] Not authorized for Apple Music. Aborting sync.")
                throw AppleMusicError.notAuthorized
            }
        }
        let recentlyPlayed = try await appleMusicService.getRecentlyPlayed(limit: 30)
        let lastSeen = getLastSeenAppleMusicSong()
        var newSongs: [Song] = []
        for song in recentlyPlayed {
            guard let playedAt = song.playedAt, let songId = song.appleMusicId else { continue }
            if let lastSeen = lastSeen, songId == lastSeen.songId, playedAt == lastSeen.playedAt {
                break // Stop at the last seen song
            }
            // --- Heuristic: If playedAt is nil, set it to now so history is populated ---
            let songWithPlayedAt: Song
            if song.playedAt == nil {
                songWithPlayedAt = Song(
                    id: song.id,
                    title: song.title,
                    artist: song.artist,
                    album: song.album,
                    albumArtUrl: song.albumArtUrl,
                    duration: song.duration,
                    genre: song.genre,
                    releaseDate: song.releaseDate,
                    createdAt: song.createdAt,
                    spotifyId: song.spotifyId,
                    appleMusicId: song.appleMusicId,
                    previewUrl: song.previewUrl,
                    externalUrls: song.externalUrls,
                    playedAt: Date()
                )
            } else {
                songWithPlayedAt = song
            }
            newSongs.append(songWithPlayedAt)
        }
        print("[ListeningHistoryService] Apple Music new songs (last seen logic): \(newSongs.count)")
        // Store new songs as recently played (oldest first)
        let fetchTimestamp = Date()
        await withTaskGroup(of: Void.self) { group in
            for (index, song) in newSongs.reversed().enumerated() {
                group.addTask {
                    do {
                        try await self.supabaseService.storeSong(song)
                        await self.storeRecentlyPlayed(song, source: "apple_music", positionInList: index, fetchTimestamp: fetchTimestamp)
                    } catch {
                        print("[syncAppleMusicHistory] Failed to store song or play: \(song.title), error: \(error)")
                    }
                }
            }
        }
        // Update the last seen song (most recent in newSongs, or if none, keep previous)
        if let mostRecent = newSongs.first {
            setLastSeenAppleMusicSong(mostRecent)
        } else if let first = recentlyPlayed.first, let playedAt = first.playedAt, let songId = first.appleMusicId {
            // If no new songs, still update to the most recent fetched
            setLastSeenAppleMusicSong(first)
        }
    }
    
    /// Sync Spotify listening history
    func syncSpotifyHistory() async throws {
        print("[ListeningHistoryService] Starting syncSpotifyHistory")
        do {
            let since = lastSyncTimestamp
            let recentlyPlayed = try await spotifyService.getRecentlyPlayed(limit: 100)
            // Only fetch songs newer than last sync
            let newSongs = recentlyPlayed.filter { song in
                guard let playedAt = song.playedAt else { return false }
                return since == nil || playedAt > since!
            }
            print("[ListeningHistoryService] Spotify new songs count: \(newSongs.count)")
            var maxPlayedAt: Date? = since
            await withTaskGroup(of: Void.self) { group in
                for song in newSongs {
                    group.addTask {
                        do {
                            try await self.supabaseService.storeSong(song)
                            await self.storeRecentlyPlayed(song, source: "spotify")
                            if let playedAt = song.playedAt {
                                if maxPlayedAt == nil || playedAt > maxPlayedAt! {
                                    maxPlayedAt = playedAt
                                }
                            }
                        } catch {
                            print("[syncSpotifyHistory] Failed to store song or play: \(song.title), error: \(error)")
                        }
                    }
                }
            }
            // Persist the latest playedAt as last sync timestamp
            if let maxPlayedAt = maxPlayedAt {
                lastSyncTimestamp = maxPlayedAt
            }
        } catch {
            print("[ListeningHistoryService] ERROR fetching Spotify recently played: \(error)")
            throw error
        }
    }
    
    /// Get recent listening history from all platforms
    /// - Parameter limit: Maximum number of items to return
    /// - Returns: Array of recently played songs
    func getRecentHistory(limit: Int = 50) async throws -> [Song] {
        return try await supabaseService.getRecentSongs(limit: limit)
    }
    
    /// Get listening history for a specific date range
    /// - Parameters:
    ///   - startDate: Start date of the range
    ///   - endDate: End date of the range
    /// - Returns: Array of songs played in the date range
    func getHistoryForDateRange(startDate: Date, endDate: Date) async throws -> [Song] {
        return try await supabaseService.getSongsInDateRange(startDate: startDate, endDate: endDate)
    }
    
    /// Get listening history for a specific artist
    /// - Parameter artist: Name of the artist
    /// - Returns: Array of songs by the artist
    func getHistoryForArtist(_ artist: String) async throws -> [Song] {
        return try await supabaseService.getSongsByArtist(artist)
    }
    
    /// Get listening history for a specific album
    /// - Parameter album: Name of the album
    /// - Returns: Array of songs from the album
    func getHistoryForAlbum(_ album: String) async throws -> [Song] {
        return try await supabaseService.getSongsByAlbum(album)
    }
    
    // Insert struct matching Supabase schema
    struct ListeningHistoryInsert: Codable {
        let id: String
        let user_id: String
        let song_id: String
        let platform_id: String?
        let timestamp: Date
        let duration_seconds: Int
        let imported_at: Date
        let source: String
        let external_reference: String?
        let album: String
        let artist: String
    }
    
    // Store a song as recently played
    func storeRecentlyPlayed(_ song: Song, source: String, positionInList: Int? = nil, fetchTimestamp: Date? = nil) async {
        // Only count plays longer than 15 seconds
        if song.duration < 15 {
            print("[ListeningHistoryService] Skipping \(song.title) because duration is less than 15 seconds (\(song.duration))")
            return
        }
        // Only store if playedAt is present
        guard let playedAt = song.playedAt else {
            print("[ListeningHistoryService] Skipping \(song.title) because playedAt is missing")
            return
        }
        print("[ListeningHistoryService] About to process song: \(song.title) (\(song.artist)), playedAt: \(String(describing: song.playedAt)), id: \(song.id), spotifyId: \(String(describing: song.spotifyId)), appleMusicId: \(String(describing: song.appleMusicId))")
        do {
            // First verify the song exists in the songs table
            let songExists = try await supabaseService.verifySongExists(song: song)
            if !songExists {
                print("[ListeningHistoryService] Song not found in database, storing it first...")
                try await supabaseService.storeSong(song)
                let verifiedAfterStore = try await supabaseService.verifySongExists(song: song)
                if !verifiedAfterStore {
                    print("[ListeningHistoryService] Failed to store song in database")
                    return
                }
            }
            guard let user = try? await supabaseService.fetchCurrentUserProfileAsync() else { return }
            let platformId: String
            if source == "apple_music" {
                platformId = appleMusicPlatformId
            } else if source == "spotify" {
                platformId = spotifyPlatformId
            } else {
                platformId = "unknown"
            }
            // --- DEDUPLICATION LOGIC (now only for songs with playedAt) ---
            let timestampToCheck = playedAt
            let externalReference = "\(source)-\(user.id)-\(song.spotifyId ?? song.appleMusicId ?? song.id.uuidString)-\(Int(playedAt.timeIntervalSince1970))"
            print("[ListeningHistoryService] Built externalReference: \(externalReference)")
            // Check if this exact play has already been recorded
            let exists = try await supabaseService.listeningHistoryExternalReferenceExists(externalReference: externalReference)
            if exists {
                print("[ListeningHistoryService] Duplicate listening history found for external_reference: \(externalReference)")
                return
            }
            // Check if this song was played very recently (within last 30 seconds)
            do {
                let recentPlays = try await supabaseService.getRecentPlaysForSong(
                    songId: song.id.uuidString,
                    userId: user.id,
                    withinSeconds: 30
                )
                if !recentPlays.isEmpty {
                    print("[ListeningHistoryService] Song was played very recently, skipping duplicate entry")
                    return
                }
            } catch {
                print("[ListeningHistoryService] Error checking recent plays, continuing with store: \(error)")
                // Continue with storing the play even if we can't check recent plays
            }
            let history = ListeningHistoryInsert(
                id: UUID().uuidString,
                user_id: String(describing: user.id),
                song_id: song.id.uuidString,
                platform_id: platformId,
                timestamp: timestampToCheck,
                duration_seconds: Int(song.duration),
                imported_at: Date(),
                source: "realtime",
                external_reference: externalReference,
                album: song.album,
                artist: song.artist
            )
            do {
                try await supabaseService.saveListeningHistory(history)
                print("[ListeningHistoryService] Successfully stored listening history for: \(song.title)")
            } catch let error as NSError {
                if error.domain == "PostgrestError" && error.code == 23505 {
                    print("[ListeningHistoryService] Duplicate play detected, not a fatal error: \(error)")
                } else {
                    print("[ListeningHistoryService] Failed to store recently played song: \(error)")
                }
            }
        } catch {
            print("[ListeningHistoryService] Failed to store recently played song: \(error)")
        }
    }

    // --- Persist and use last sync timestamp ---
    private let lastSyncKey = "lastListeningHistorySyncTimestamp"
    private var lastSyncTimestamp: Date? {
        get {
            if let time = UserDefaults.standard.object(forKey: lastSyncKey) as? Double {
                return Date(timeIntervalSince1970: time)
            }
            return nil
        }
        set {
            if let value = newValue {
                UserDefaults.standard.set(value.timeIntervalSince1970, forKey: lastSyncKey)
            }
        }
    }
    
    /// Utility: Reset the last sync timestamp for debugging or full re-sync
    func resetLastSyncTimestamp() {
        UserDefaults.standard.removeObject(forKey: lastSyncKey)
        print("[ListeningHistoryService] Last sync timestamp has been reset. Next sync will fetch all available plays.")
    }
}

// MARK: - Spotify API Response Types

struct SpotifyRecentlyPlayedResponse: Codable {
    let items: [SpotifyPlayHistoryObject]
}

struct SpotifyPlayHistoryObject: Codable {
    let track: SpotifyTrackObject
    let playedAt: String
    
    enum CodingKeys: String, CodingKey {
        case track
        case playedAt = "played_at"
    }
}

struct SpotifyTrackObject: Codable {
    let id: String
    let name: String
    let durationMs: Int
    let artists: [SpotifyArtistObject]
    let album: SpotifyAlbumObject
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case durationMs = "duration_ms"
        case artists
        case album
    }
}

struct SpotifyArtistObject: Codable {
    let id: String
    let name: String
}

struct SpotifyAlbumObject: Codable {
    let id: String
    let name: String
    let images: [SpotifyImageObject]
}

struct SpotifyImageObject: Codable {
    let url: String
    let width: Int?
    let height: Int?
} 
