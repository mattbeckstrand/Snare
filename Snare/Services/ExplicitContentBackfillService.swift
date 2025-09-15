import Foundation
import MusicKit

@MainActor
class ExplicitContentBackfillService {
    static let shared = ExplicitContentBackfillService()
    
    private init() {}
    
    /// Backfill explicit flags for Apple Music songs using MusicKit
    func backfillAppleMusicExplicitFlags() async throws {
        print("🍎 Starting Apple Music explicit flag backfill using MusicKit...")
        
        // Get songs without explicit flags that have Apple Music IDs
        let songs = try await MusicService.shared.fetchSongsWithoutExplicitFlag()
        let appleMusicSongs = songs.filter { $0.appleMusicId != nil }
        
        print("📊 Found \(appleMusicSongs.count) Apple Music songs to update")
        
        var updated = 0
        var failed = 0
        
        for (index, song) in appleMusicSongs.enumerated() {
            guard let appleMusicId = song.appleMusicId else { continue }
            
            do {
                // Use MusicKit to get song details
                let musicId = MusicItemID(appleMusicId)
                let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: musicId)
                let response = try await request.response()
                
                if let appleSong = response.items.first {
                    let isExplicit = appleSong.contentRating == .explicit
                    
                    // Update in database
                    try await MusicService.shared.updateSongExplicitFlag(songId: song.id, isExplicit: isExplicit)
                    updated += 1
                    
                    let explicitText = isExplicit ? "🅴" : "🅲"
                    print("✅ [\(index + 1)/\(appleMusicSongs.count)] Updated: \(song.title) by \(song.artist) \(explicitText)")
                } else {
                    failed += 1
                    print("❌ [\(index + 1)/\(appleMusicSongs.count)] Song not found: \(song.title)")
                }
            } catch {
                failed += 1
                print("❌ [\(index + 1)/\(appleMusicSongs.count)] Error processing \(song.title): \(error)")
            }
            
            // Rate limiting
            try await Task.sleep(nanoseconds: 200_000_000)
            
            if (index + 1) % 25 == 0 {
                print("📈 Progress: \(index + 1)/\(appleMusicSongs.count) processed, \(updated) updated, \(failed) failed")
            }
        }
        
        print("\n🎉 MusicKit backfill complete!")
        print("📊 Summary: \(updated) updated, \(failed) failed")
    }

    /// Backfill explicit flags using Apple Music first, then Spotify (uses in-app user tokens; no Spotify client secret required)
    func backfillExplicitFlags(storefront: String = "us", treatUnknownAsExplicit: Bool = false) async throws {
        print("🚀 Starting explicit flag backfill (Apple Music → Spotify)...")
        
        let songs = try await MusicService.shared.fetchSongsWithoutExplicitFlag()
        print("📊 Found \(songs.count) songs to update")
        
        var updated = 0
        var failed = 0
        
        for (index, song) in songs.enumerated() {
            var isExplicitApple: Bool? = nil
            var isExplicitSpotify: Bool? = nil
            
            // Apple Music (preferred)
            if let appleMusicId = song.appleMusicId {
                do {
                    isExplicitApple = try await fetchAppleExplicitFlag(appleMusicId: appleMusicId, title: song.title, artist: song.artist)
                } catch {
                    print("[Backfill][AM] Failed for id=\(appleMusicId) title=\(song.title): \(error)")
                }
            }
            
            // Spotify (fallback) via user's OAuth access token (no client secret)
            if isExplicitApple != true, let spotifyId = song.spotifyId {
                do {
                    let track = try await SpotifyService.shared.getTrack(id: spotifyId)
                    isExplicitSpotify = track.explicit
                } catch {
                    print("[Backfill][SP] Failed for id=\(spotifyId) title=\(song.title): \(error)")
                }
            }
            
            // Decide: explicit if any platform is explicit
            let finalExplicit: Bool = {
                if isExplicitApple == true || isExplicitSpotify == true { return true }
                if isExplicitApple == nil && isExplicitSpotify == nil { return treatUnknownAsExplicit }
                return false
            }()
            
            do {
                try await MusicService.shared.updateSongExplicitFlag(songId: song.id, isExplicit: finalExplicit)
                updated += 1
                let src = (isExplicitApple != nil && isExplicitSpotify != nil) ? "AM+SP" : (isExplicitApple != nil ? "AM" : (isExplicitSpotify != nil ? "SP" : "UNK"))
                let explicitText = finalExplicit ? "🅴" : "🅲"
                print("✅ [\(index + 1)/\(songs.count)] Updated: \(song.title) by \(song.artist) \(explicitText) [\(src)]")
            } catch {
                failed += 1
                print("❌ [\(index + 1)/\(songs.count)] Failed to update DB for \(song.title): \(error)")
            }
            
            try await Task.sleep(nanoseconds: 150_000_000)
            if (index + 1) % 50 == 0 {
                print("📈 Progress: \(index + 1)/\(songs.count) processed, \(updated) updated, \(failed) failed")
            }
        }
        
        print("\n🎉 Backfill complete!")
        print("📊 Summary: \(updated) updated, \(failed) failed")
    }
    
    /// Attempts to fetch explicit flag from Apple Music.
    /// If the provided ID isn't a valid catalog ID (e.g., starts with "i." or non-numeric),
    /// falls back to a catalog search by title and artist.
    private func fetchAppleExplicitFlag(appleMusicId: String, title: String, artist: String) async throws -> Bool? {
        // Heuristic: Apple Music catalog IDs are numeric. Skip invalid IDs.
        let isNumericId = CharacterSet.decimalDigits.isSuperset(of: CharacterSet(charactersIn: appleMusicId))
        
        if isNumericId {
            let musicId = MusicItemID(appleMusicId)
            let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: musicId)
            let response = try await request.response()
            if let appleSong = response.items.first {
                return appleSong.contentRating == .explicit
            }
        }
        
        // Fallback: search by title + artist if ID is not usable or fetch failed.
        let term = "\(title) \(artist)"
        var search = MusicCatalogSearchRequest(term: term, types: [MusicKit.Song.self])
        search.limit = 1
        let searchResponse = try await search.response()
        if let found = searchResponse.songs.first {
            return found.contentRating == .explicit
        }
        return nil
    }
}

// Add these methods to MusicService.swift
extension MusicService {
    func fetchSongsWithoutExplicitFlag() async throws -> [Song] {
        let client = SupabaseService.shared.client
        
        let songs: [Song] = try await client.database
            .from("songs")
            .select()
            .is("is_explicit", value: nil)
            .or("spotify_id.not.is.null,apple_music_id.not.is.null")
            .limit(1000)
            .execute()
            .value
            
        return songs
    }
    
    func updateSongExplicitFlag(songId: UUID, isExplicit: Bool) async throws {
        let client = SupabaseService.shared.client
        
        try await client.database
            .from("songs")
            .update(["is_explicit": isExplicit])
            .eq("id", value: songId.uuidString)
            .execute()
    }
}
