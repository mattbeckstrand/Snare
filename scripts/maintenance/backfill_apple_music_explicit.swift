#!/usr/bin/env swift

import Foundation

// Apple Music only backfill script - no Spotify credentials needed

struct Song: Codable {
    let id: String
    let appleMusicId: String?
    let title: String
    let artist: String
    
    enum CodingKeys: String, CodingKey {
        case id, title, artist
        case appleMusicId = "apple_music_id"
    }
}

struct AppleMusicSong: Codable {
    let id: String
    let attributes: AppleMusicAttributes
}

struct AppleMusicAttributes: Codable {
    let contentRating: String?
}

// Configuration - already filled in with your values
let supabaseUrl = "https://azxbkaquruqaqralmiaz.supabase.co"
let supabaseKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"
let appleMusicDeveloperToken = "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6IlVNN1daR0RYOTQifQ.eyJpYXQiOjE3NDY5MTEyNjQsImV4cCI6MTc2MjQ2MzI2NCwiYXVkIjoiaHR0cHM6Ly9hcHBsZWlkLmFwcGxlLmNvbSIsImlzcyI6IkFDVDI5OTZEM00iLCJzdWIiOiJjb20uamFja3Fjb29rLnNuYXJlIn0.B1xgxe2N5v6bflUERsBNhiA1l9XaiokAkMNTPdE_JdDLb05NnFPf9FSNTA-vOemGZqZGRsHzCOMpaVOE-FJbcw"

// MARK: - Helper Functions

func fetchAppleMusicSongsWithoutExplicitFlag() async throws -> [Song] {
    let url = URL(string: "\(supabaseUrl)/rest/v1/songs?select=id,apple_music_id,title,artist&is_explicit=is.null&apple_music_id=not.is.null&limit=1000")!
    var request = URLRequest(url: url)
    request.setValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
    request.setValue(supabaseKey, forHTTPHeaderField: "apikey")
    
    let (data, _) = try await URLSession.shared.data(for: request)
    return try JSONDecoder().decode([Song].self, from: data)
}

func getAppleMusicTrackExplicit(appleMusicId: String) async throws -> Bool? {
    let url = URL(string: "https://api.music.apple.com/v1/catalog/us/songs/\(appleMusicId)")!
    var request = URLRequest(url: url)
    request.setValue("Bearer \(appleMusicDeveloperToken)", forHTTPHeaderField: "Authorization")
    
    let (data, response) = try await URLSession.shared.data(for: request)
    
    if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
        print("Failed to fetch Apple Music track \(appleMusicId): \(httpResponse.statusCode)")
        return nil
    }
    
    let apiResponse = try JSONDecoder().decode([String: [AppleMusicSong]].self, from: data)
    guard let song = apiResponse["data"]?.first else {
        return nil
    }
    
    return song.attributes.contentRating == "explicit"
}

func updateSongExplicitFlag(songId: String, isExplicit: Bool) async throws {
    let url = URL(string: "\(supabaseUrl)/rest/v1/songs?id=eq.\(songId)")!
    var request = URLRequest(url: url)
    request.httpMethod = "PATCH"
    request.setValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
    request.setValue(supabaseKey, forHTTPHeaderField: "apikey")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    
    let body = ["is_explicit": isExplicit]
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    
    let (_, response) = try await URLSession.shared.data(for: request)
    
    if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode >= 400 {
        throw NSError(domain: "UpdateError", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: "Failed to update song \(songId)"])
    }
}

// MARK: - Main Script

@main
struct BackfillScript {
    static func main() async {
        print("🍎 Starting Apple Music explicit flag backfill...")
        
        do {
            // Fetch songs without explicit flag (Apple Music only)
            print("📡 Fetching Apple Music songs without explicit flag...")
            let songs = try await fetchAppleMusicSongsWithoutExplicitFlag()
            print("📊 Found \(songs.count) Apple Music songs to update")
            
            var updated = 0
            var failed = 0
            
            // Process in batches to avoid rate limiting
            for (index, song) in songs.enumerated() {
                guard let appleMusicId = song.appleMusicId else {
                    print("⚠️  Song \(song.title) has no Apple Music ID, skipping...")
                    continue
                }
                
                do {
                    // Get explicit flag from Apple Music
                    if let isExplicit = try await getAppleMusicTrackExplicit(appleMusicId: appleMusicId) {
                        // Update in database
                        try await updateSongExplicitFlag(songId: song.id, isExplicit: isExplicit)
                        updated += 1
                        
                        let explicitText = isExplicit ? "🅴" : "🅲"
                        print("✅ [\(index + 1)/\(songs.count)] Updated: \(song.title) by \(song.artist) \(explicitText)")
                    } else {
                        failed += 1
                        print("❌ [\(index + 1)/\(songs.count)] Failed to get explicit flag for: \(song.title)")
                    }
                } catch {
                    failed += 1
                    print("❌ [\(index + 1)/\(songs.count)] Error processing \(song.title): \(error)")
                }
                
                // Rate limiting: wait 200ms between requests (more conservative for Apple)
                try await Task.sleep(nanoseconds: 200_000_000)
                
                // Progress update every 25 songs
                if (index + 1) % 25 == 0 {
                    print("📈 Progress: \(index + 1)/\(songs.count) processed, \(updated) updated, \(failed) failed")
                }
            }
            
            print("\n🎉 Apple Music backfill complete!")
            print("📊 Summary:")
            print("   - Total songs processed: \(songs.count)")
            print("   - Successfully updated: \(updated)")
            print("   - Failed: \(failed)")
            
        } catch {
            print("💥 Script failed: \(error)")
            exit(1)
        }
    }
}
