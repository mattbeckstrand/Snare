#!/usr/bin/env swift

import Foundation

// This script backfills the is_explicit flag for existing songs in the database
// Run this from the project root directory

// MARK: - Models (simplified for script)

struct Song: Codable {
    let id: String
    let spotifyId: String?
    let appleMusicId: String?
    let title: String
    let artist: String
    
    enum CodingKeys: String, CodingKey {
        case id, title, artist
        case spotifyId = "spotify_id"
        case appleMusicId = "apple_music_id"
    }
}

struct SpotifyTrack: Codable {
    let explicit: Bool?
}

struct AppleMusicSong: Codable {
    let id: String
    let attributes: AppleMusicAttributes
}

struct AppleMusicAttributes: Codable {
    let contentRating: String?
}

// MARK: - Configuration
// You need to fill these in from your Info.plist or .env file

let supabaseUrl = "https://azxbkaquruqaqralmiaz.supabase.co"
let supabaseKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF6eGJrYXF1cnVxYXFyYWxtaWF6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDMzOTI0MDUsImV4cCI6MjA1ODk2ODQwNX0.Y2-AIW3uGN7Ltt9hgCAmdBEnk27LE2QIk4hkHkLlZzc"
let spotifyClientId = "e7a9de1dc8ae40e9b95e9a0133acbd37"
let spotifyClientSecret = "YOUR_SPOTIFY_CLIENT_SECRET"  // Get this from Spotify Dashboard
let appleMusicDeveloperToken = "eyJhbGciOiJFUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6IlVNN1daR0RYOTQifQ.eyJpYXQiOjE3NDY5MTEyNjQsImV4cCI6MTc2MjQ2MzI2NCwiYXVkIjoiaHR0cHM6Ly9hcHBsZWlkLmFwcGxlLmNvbSIsImlzcyI6IkFDVDI5OTZEM00iLCJzdWIiOiJjb20uamFja3Fjb29rLnNuYXJlIn0.B1xgxe2N5v6bflUERsBNhiA1l9XaiokAkMNTPdE_JdDLb05NnFPf9FSNTA-vOemGZqZGRsHzCOMpaVOE-FJbcw"

// MARK: - Instructions
/*
To run this script:

1. Fill in your actual credentials above:
   - supabaseUrl: Get from Info.plist SUPABASE_URL
   - supabaseKey: Get from Info.plist SUPABASE_ANON_KEY  
   - spotifyClientId: Get from Info.plist SPOTIFY_CLIENT_ID
   - spotifyClientSecret: Get from your Spotify app dashboard
   - appleMusicDeveloperToken: Get from Apple Developer Portal (requires Apple Music API access)

2. Make the script executable:
   chmod +x backfill_explicit_flags.swift

3. Run it:
   ./backfill_explicit_flags.swift

Note: This processes 1000 songs at a time. Run multiple times if you have more.
The script includes rate limiting to avoid hitting Spotify API limits.
*/

// MARK: - Helper Functions

func getSpotifyAccessToken() async throws -> String {
    let url = URL(string: "https://accounts.spotify.com/api/token")!
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    
    let credentials = "\(spotifyClientId):\(spotifyClientSecret)"
    let credentialsData = credentials.data(using: .utf8)!
    let base64Credentials = credentialsData.base64EncodedString()
    request.setValue("Basic \(base64Credentials)", forHTTPHeaderField: "Authorization")
    
    let body = "grant_type=client_credentials"
    request.httpBody = body.data(using: .utf8)
    
    let (data, _) = try await URLSession.shared.data(for: request)
    let response = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    return response["access_token"] as! String
}

func fetchSongsWithoutExplicitFlag() async throws -> [Song] {
    let url = URL(string: "\(supabaseUrl)/rest/v1/songs?select=id,spotify_id,apple_music_id,title,artist&is_explicit=is.null&or=(spotify_id.not.is.null,apple_music_id.not.is.null)&limit=1000")!
    var request = URLRequest(url: url)
    request.setValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
    request.setValue(supabaseKey, forHTTPHeaderField: "apikey")
    
    let (data, _) = try await URLSession.shared.data(for: request)
    return try JSONDecoder().decode([Song].self, from: data)
}

func getSpotifyTrackExplicit(spotifyId: String, accessToken: String) async throws -> Bool? {
    let url = URL(string: "https://api.spotify.com/v1/tracks/\(spotifyId)")!
    var request = URLRequest(url: url)
    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    
    let (data, response) = try await URLSession.shared.data(for: request)
    
    if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
        print("Failed to fetch track \(spotifyId): \(httpResponse.statusCode)")
        return nil
    }
    
    let track = try JSONDecoder().decode(SpotifyTrack.self, from: data)
    return track.explicit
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
    
    let response = try JSONDecoder().decode([String: [AppleMusicSong]].self, from: data)
    guard let song = response["data"]?.first else {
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
        print("🎵 Starting explicit flag backfill...")
        
        do {
            // Get Spotify access token
            print("🔑 Getting Spotify access token...")
            let accessToken = try await getSpotifyAccessToken()
            print("✅ Got Spotify access token")
            
            // Fetch songs without explicit flag
            print("📡 Fetching songs without explicit flag...")
            let songs = try await fetchSongsWithoutExplicitFlag()
            print("📊 Found \(songs.count) songs to update")
            
            var updated = 0
            var failed = 0
            
            // Process in batches to avoid rate limiting
            for (index, song) in songs.enumerated() {
                var isExplicit: Bool? = nil
                
                do {
                    // Try Spotify first if available
                    if let spotifyId = song.spotifyId {
                        isExplicit = try await getSpotifyTrackExplicit(spotifyId: spotifyId, accessToken: accessToken)
                    }
                    // Fall back to Apple Music if Spotify failed or not available
                    else if let appleMusicId = song.appleMusicId {
                        isExplicit = try await getAppleMusicTrackExplicit(appleMusicId: appleMusicId)
                    }
                    else {
                        print("⚠️  Song \(song.title) has no platform ID, skipping...")
                        continue
                    }
                    
                    // Update database if we got a result
                    if let explicitFlag = isExplicit {
                        try await updateSongExplicitFlag(songId: song.id, isExplicit: explicitFlag)
                        updated += 1
                        
                        let explicitText = explicitFlag ? "🅴" : "🅲"
                        let platform = song.spotifyId != nil ? "Spotify" : "Apple Music"
                        print("✅ [\(index + 1)/\(songs.count)] Updated: \(song.title) by \(song.artist) \(explicitText) (\(platform))")
                    } else {
                        failed += 1
                        print("❌ [\(index + 1)/\(songs.count)] Failed to get explicit flag for: \(song.title)")
                    }
                } catch {
                    failed += 1
                    print("❌ [\(index + 1)/\(songs.count)] Error processing \(song.title): \(error)")
                }
                
                // Rate limiting: wait 100ms between requests
                try await Task.sleep(nanoseconds: 100_000_000)
                
                // Progress update every 50 songs
                if (index + 1) % 50 == 0 {
                    print("📈 Progress: \(index + 1)/\(songs.count) processed, \(updated) updated, \(failed) failed")
                }
            }
            
            print("\n🎉 Backfill complete!")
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
