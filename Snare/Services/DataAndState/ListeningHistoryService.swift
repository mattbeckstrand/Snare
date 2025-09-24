import Foundation
import Combine
import MusicKit
import Supabase

@MainActor
final class ListeningHistoryService: ObservableObject {
    static let shared = ListeningHistoryService()
    
    // DELETED: Sync coordination moved to SyncManager
    
    private let client: SupabaseClient?
    @Published var initializationError: String?
    
    private let supabaseService = SupabaseService.shared
    private let profileService = ProfileService.shared
    private let musicService = MusicService.shared
    private let appleMusicService = AppleMusicService.shared
    private let spotifyService = SpotifyService.shared
    private let appleMusicDedup = AppleMusicDeduplicationService.shared
    private let dateFormatter = ISO8601DateFormatter()
    
    // DELETED: Platform ID cache - using hardcoded constants instead
    
            // Replace these with actual UUIDs from the music_platforms table
    private let appleMusicPlatformId = "245d86e8-4d9a-4e6b-8c6c-551b3830f4af"
    private let spotifyPlatformId = "b715612c-4085-45a6-9894-83c77448d6e5"
    
    // DELETED: Stats tracking moved to SyncManager
    
    private init() {
        // Check if configuration is valid
        guard AppConfig.shared.isConfigurationValid else {
            self.client = nil
            self.initializationError = AppConfig.shared.configurationError
            return
        }
        
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            self.client = nil
            self.initializationError = "Invalid Supabase URL in configuration"
            return
        }
        
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
        self.initializationError = nil
        
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        
        // DELETED: Stats loading moved to SyncManager
    }
    
    // Sync both Spotify and Apple Music history with concurrency protection
    func syncAllPlatforms() async {
        guard let client = client else {
            return
        }
        
        // Don't sync if user is not authenticated
        guard AuthService.shared.session != nil else { 
            return 
        }
        
        // DELETED: Sync coordination handled by SyncManager
        
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                // Default to true if the key has never been set
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()

        // Use parallel sync for better performance
        let totalNewSongs = await withTaskGroup(of: Int.self) { group in
            group.addTask {
                return await self.syncAppleMusicHistory()
            }
            
            group.addTask {
                return await self.syncSpotifyHistory()
            }
            
            var total = 0
            for await count in group {
                total += count
            }
            return total
        }
        
        // Post single notification at the end if any new plays were synced
        if totalNewSongs > 0 {
            NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
        }
    }
    
    // DELETED: syncOnboardingTracks - use regular sync instead
    
    // DELETED: syncOnboardingTracksForPlatform - use regular sync instead
    
    // DELETED: fetchCombinedActivityFeed - dead code, not used anywhere
    
    // MARK: - Platform-Specific Sync
    
    // Apple Music sync with authorization, privacy checks, and error handling
    func syncAppleMusicHistory(limit: Int? = nil) async -> Int {
        guard let client = client else {
            return 0
        }
        
        // Check privacy settings
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()
        if !enableHistory {
            return 0
        }
        
        // Check authorization
        var isAuthorized = await AppleMusicAuthService.shared.isAuthorized()
        if !isAuthorized {
            _ = await AppleMusicAuthService.shared.requestAuthorization()
            isAuthorized = await AppleMusicAuthService.shared.isAuthorized()
        }
        
        guard isAuthorized else {
            return 0
        }
        
        // Perform sync with error handling
        do {
            let applePlays = try await syncAppleMusic(limit: limit)
            Task {
                await SupabaseService.shared.logSyncEvent(
                    platform: "apple_music",
                    status: "success",
                    tracksProcessed: applePlays
                )
            }
            return applePlays
        } catch {
            Task {
                await SupabaseService.shared.logSyncEvent(
                    platform: "apple_music",
                    status: "failed",
                    errorMessage: error.localizedDescription
                )
            }
            return 0
        }
    }
    
    // Spotify sync with authorization, privacy checks, and error handling
    func syncSpotifyHistory(limit: Int? = nil) async -> Int {
        guard let client = client else {
            return 0
        }
        
        // Check privacy settings
        let enableHistory: Bool = {
            if UserDefaults.standard.object(forKey: "enableListeningHistory") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "enableListeningHistory")
        }()
        if !enableHistory {
            return 0
        }
        
        // Perform sync with error handling
        do {
            if let connection = try await SpotifyAuthService.shared.getTokens() {
                // Check if user has full access (not waitlisted)
                if connection.status == "waitlisted" {
                    return 0
                }
                
                let spotifyPlays = try await syncSpotify(limit: limit)
                
                Task {
                    await SupabaseService.shared.logSyncEvent(
                        platform: "spotify",
                        status: "success",
                        tracksProcessed: spotifyPlays
                    )
                }
                
                return spotifyPlays
            } else {
                return 0
            }
        } catch {
            Task {
                await SupabaseService.shared.logSyncEvent(
                    platform: "spotify",
                    status: "failed",
                    errorMessage: error.localizedDescription
                )
            }
            return 0
        }
    }
    
    // DELETED: syncAppleMusicHistoryInternal - consolidated into syncAppleMusicHistory
    
    // DELETED: syncSpotifyHistoryInternal - consolidated into syncSpotifyHistory
    
    // MARK: - Song Playback
    
    func fetchLastListenedSong(for userId: String) async -> Song? {
        guard let client = client else {
            return nil
        }
        
        do {
            // First, check if the user has listening activity privacy enabled
            let userProfile: Profile? = try await supabaseService.fetchUserProfileAsync(userId: userId)
            
            // Check privacy settings - if show_listening_activity is false, don't show any history
            if let privacySettings = userProfile?.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                return nil
            }
            
            let history: [ListeningHistory] = try await supabaseService.fetchListeningHistory(userId: UUID(uuidString: userId)!, limit: 1)
            guard let lastListen = history.first, var song = lastListen.song else {
                return nil
            }
            
            // Create a new song instance with the correct playedAt timestamp
            let songWithTimestamp = Song(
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
                playedAt: lastListen.timestamp, // Use the history timestamp
                isrc: song.isrc,
                about: song.about
            )
            
            return songWithTimestamp
        } catch {
            return nil
        }
    }
    
    // MARK: - Internal Sync Methods (no concurrency protection)
    
    // PHASE 1 OPTIMIZATION: Updated to support limit parameter for quick sync
    // DELETED: performAppleMusicSync - consolidated into syncAppleMusicHistory
    
    // DELETED: performSpotifySync - consolidated into syncSpotifyHistory
    
    // DELETED: performAppleMusicSyncOnboarding - use regular sync instead
    
    // DELETED: performSpotifySyncOnboarding - use regular sync instead
    
    // PHASE 1 OPTIMIZATION: Updated to support limit parameter for quick sync
    private func syncAppleMusic(limit: Int? = nil) async throws -> Int {
        // DELETED: Apple Music sync coordination - handled by parent sync coordination
        
        print("🎵 syncAppleMusic: Starting Apple Music sync with limit \(limit ?? 30)")
        
        var newPlaysCount = 0

        // PHASE 1 OPTIMIZATION: Use provided limit or default to 30
        let syncLimit = limit ?? 30
        let recentlyPlayed = try await AppleMusicService.shared.getRecentlyPlayed(limit: syncLimit)


        if recentlyPlayed.isEmpty {

            return 0
        }
        
        // Use Apple Music deduplication service to filter new songs
        guard let currentUserId = try? await profileService.getCurrentUserId() else {
            print("🎵 syncAppleMusic: Could not get current user ID")
            return 0
        }
        
        let songsToStore = await appleMusicDedup.filterNewSongs(recentlyPlayed, userId: currentUserId)
        
        print("🎵 syncAppleMusic: Found \(songsToStore.count) new songs to process")
        
        // If no new songs to store, we're done
        if songsToStore.isEmpty {
            print("🎵 syncAppleMusic: No new songs to store, sync complete")
            return 0
        }
        
        // Store the songs in chronological order (oldest first)
        for song in songsToStore.reversed() {
            // Check for cancellation before storing each song
            try Task.checkCancellation()
            
            if await storeRecentlyPlayed(song, source: "apple_music") {
                newPlaysCount += 1
                // Push incremental UI update for faster feedback
                NotificationCenter.default.post(name: .listeningHistorySynced, object: nil)
            }
        }
        
        // Update deduplication state if we processed new songs
        if newPlaysCount > 0 {
            appleMusicDedup.markSongsAsProcessed(recentlyPlayed)
        }
        
        print("🎵 syncAppleMusic: Sync completed with \(newPlaysCount) new songs")
        return newPlaysCount
    }
    
    // PHASE 1 OPTIMIZATION: Updated to support limit parameter for quick sync
    private func syncSpotify(limit: Int? = nil) async throws -> Int {
        var newPlaysCount = 0

        // PHASE 1 OPTIMIZATION: Use provided limit or default to 50
        let syncLimit = limit ?? 50
        // Fetch recent tracks (Spotify handles incremental sync internally)
        let recentlyPlayed = try await SpotifyService.shared.getRecentlyPlayed(limit: syncLimit, after: nil)

        // Process all recently played songs. The storeRecentlyPlayed function now handles
        // robust deduplication, allowing for ISRC enrichment.
        for song in recentlyPlayed {
            if await storeRecentlyPlayed(song, source: "spotify") {
                newPlaysCount += 1
            }
        }
        
        return newPlaysCount
    }
    
    // DELETED: syncAppleMusicOnboarding - use regular sync with limit instead
    
    // DELETED: syncSpotifyOnboarding - use regular sync with limit instead
    
    // DELETED: Apple Music deduplication logic moved to AppleMusicDeduplicationService
    
    // DELETED: getAppleMusicSyncStatus - use SyncManager status instead
    

    
    // MARK: - Listening History Database Operations
    
    // DELETED: listeningHistoryExists - use SupabaseService.fetchListeningHistory instead
    
    // DELETED: listeningHistoryExternalReferenceExists - can be replaced with SupabaseService query
    
    // DELETED: getRecentPlaysForSong - use SupabaseService.fetchListeningHistory with date filtering

    // DELETED: getRecentHistory - use UnifiedSongService.shared.getRecentlyPlayed directly
    
    // DELETED: getHistoryForDateRange - use MusicService.getSongsInDateRange directly
    
    // DELETED: getHistoryForArtist - use MusicService.getSongsByArtist directly
    
    // DELETED: getHistoryForAlbum - use MusicService.getSongsByAlbum directly

    // DELETED: getLastSpotifySyncTimestamp - Spotify handles incremental sync internally
    
    /// Fetch recent activity for multiple users - gets recent listening history per user
    /// This ensures fair distribution of results across users (not dominated by heavy listeners)
    func getRecentActivityForUsers(userIds: [UUID]) async throws -> [ListeningHistory] {
        guard !userIds.isEmpty else { return [] }
        
        // Fetch recent activity for each user individually to ensure fair distribution
        // This prevents one heavy user from dominating the results
        var allActivity: [ListeningHistory] = []
        
        await withTaskGroup(of: [ListeningHistory].self) { group in
            for userId in userIds {
                group.addTask {
                    do {
                        // Get recent 20 songs per user for fair distribution
                        return try await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 20)
                    } catch {
                        return []
                    }
                }
            }
            
            for await userActivity in group {
                allActivity.append(contentsOf: userActivity)
            }
        }
        
        // Sort by timestamp descending to get most recent across all users
        return allActivity.sorted { $0.timestamp > $1.timestamp }
    }
    
    /// Fetch a set of canonical song IDs the current user has listened to recently
    /// - Parameter limit: Maximum number of rows to scan
    /// - Returns: Set of `UUID` song IDs from `listening_history`
    func fetchListenedSongIds(limit: Int = 5000) async -> Set<UUID> {
        guard let client = client, let userId = try? await profileService.getCurrentUserId() else {
            return []
        }
        do {
            struct Row: Decodable { let song_id: String }
            let rows: [Row] = try await client.database
                .from("listening_history")
                .select("song_id")
                .eq("user_id", value: userId.uuidString)
                .order("timestamp", ascending: false)
                .limit(limit)
                .execute()
                .value
            var result: Set<UUID> = []
            for r in rows {
                if let id = UUID(uuidString: r.song_id) { result.insert(id) }
            }
            return result
        } catch {
            return []
        }
    }

    // DELETED: normalizeArtworkUrl - use SupabaseService.normalizeListeningHistoryArtworkUrls instead
    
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
        let share_type: String
        let share_message: String?
        let is_promoted: Bool
        
        // Default initializer for routine listening
        init(id: String, user_id: String, song_id: String, platform_id: String?, timestamp: Date, duration_seconds: Int, imported_at: Date, source: String, external_reference: String?, album: String, artist: String, share_type: String = "routine", share_message: String? = nil, is_promoted: Bool = false) {
            self.id = id
            self.user_id = user_id
            self.song_id = song_id
            self.platform_id = platform_id
            self.timestamp = timestamp
            self.duration_seconds = duration_seconds
            self.imported_at = imported_at
            self.source = source
            self.external_reference = external_reference
            self.album = album
            self.artist = artist
            self.share_type = share_type
            self.share_message = share_message
            self.is_promoted = is_promoted
        }
    }
    
    // Store a song as recently played
    func storeRecentlyPlayed(_ song: Song, source: String, positionInList: Int? = nil, fetchTimestamp: Date? = nil) async -> Bool {
        
        guard let client = client else {




            return false
        }
        
        // Only count plays longer than 15 seconds
        if song.duration < 15 {



            return false
        }
        
        // Only store if playedAt is present
        guard let playedAt = song.playedAt else {

            return false
        }
        

        
        do {
            // First verify the song exists in the songs table
            let songExists = try await musicService.verifySongExists(song: song)
            if !songExists {

                try await musicService.storeSong(song)
                let verifiedAfterStore = try await musicService.verifySongExists(song: song)
                if !verifiedAfterStore {

                    return false
                }

            } else {

            }
            
            // Get the canonical song ID from the database (in case we found an existing song)
            let canonicalSongId = try await musicService.getCanonicalSongId(for: song)

            
            guard let user = try? await profileService.fetchCurrentUserProfileAsync() else { 

                return false
            }
            
            // Respect re-enable moment: if user previously had show_listening_activity off and turned it on,
            // start counting from the precise resume marker (last known DB play), otherwise fall back to enable timestamp.
            let resumeKey = "listening_activity_resume_marker_\(user.id)"
            let enableKey = "listening_activity_enabled_at_\(user.id)"
            if let resumeTs = UserDefaults.standard.object(forKey: resumeKey) as? Double {
                let resumeAt = Date(timeIntervalSince1970: resumeTs)
                if playedAt <= resumeAt { // skip anything at or before the marker
                    return false
                }
            } else if let ts = UserDefaults.standard.object(forKey: enableKey) as? Double {
                let enabledAt = Date(timeIntervalSince1970: ts)
                if playedAt < enabledAt {
                    return false
                }
            }

            // Use hardcoded platform IDs directly
            let platformId: String
            switch source {
            case "spotify":
                platformId = spotifyPlatformId
            case "apple_music":
                platformId = appleMusicPlatformId
            default:
                print("❌ storeRecentlyPlayed: Unknown source platform: \(source)")
                return false
            }

            
            // --- DEDUPLICATION LOGIC (now only for songs with playedAt) ---
            let timestampToCheck = playedAt
            let externalReference = "\(source)-\(user.id)-\(song.spotifyId ?? song.appleMusicId ?? song.id.uuidString)-\(Int(playedAt.timeIntervalSince1970))"
            
            // Skip external reference check for now - deduplication handled elsewhere
            // TODO: Replace with SupabaseService query if needed
            
            // Skip recent plays check for now - simplified deduplication
            // TODO: Replace with SupabaseService.fetchListeningHistory if needed
            
            let history = ListeningHistoryInsert(
                id: UUID().uuidString,
                user_id: String(describing: user.id),
                song_id: canonicalSongId.uuidString,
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


                return true
                
            } catch let error as NSError {
                if error.domain == "PostgrestError" && error.code == 23505 {

                    // Duplicate play detected, not a fatal error

                    return true // Return true since this is effectively "stored" (duplicate in DB)
                } else {


                    // Failed to store recently played song
                }
            }
        } catch {

            // Failed to store recently played song

        }
        
        return false
    }

    // Note: storeAppleMusicPlay method removed - now using storeRecentlyPlayed for all platforms

    // DELETED: Sync timestamp tracking moved to SyncManager
    
    // DELETED: Reset timestamp utility moved to SyncManager

    func reset() {
        // Reset Apple Music deduplication
        appleMusicDedup.reset()
        
        // Other caches managed by their respective services
    }
    
    // DELETED: updateSyncStats moved to SyncManager
    
    // MARK: - Private Helper Functions
    
    // processAndStoreSong is now redundant and has been removed. 
    // The unified sync logic now calls storeRecentlyPlayed directly.
    
    // DELETED: getCurrentUserId - use ProfileService.getCurrentUserId directly

    // MARK: – Platform ID helpers

    // DELETED: resolvePlatformId - using hardcoded constants instead

    // DELETED: resolvePlatformId(for song) - using hardcoded constants instead
    
    // DELETED: checkIfSongAlreadyInHistory - use SupabaseService.fetchListeningHistory instead
}




