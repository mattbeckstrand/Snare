import Foundation

final class MusicBrainzAlbumService {
    static let shared = MusicBrainzAlbumService()
    private init() {}
    
    struct MusicBrainzAlbumSearchResponse: Codable {
        let releases: [MusicBrainzRelease]
    }
    
    struct MusicBrainzRelease: Codable {
        let id: String
        let title: String
        let artistCredit: [ArtistCredit]?
        let date: String?
        
        enum CodingKeys: String, CodingKey {
            case id, title, date
            case artistCredit = "artist-credit"
        }
    }
    
    struct ArtistCredit: Codable {
        let name: String
        let artist: Artist
    }
    
    struct Artist: Codable {
        let id: String
        let name: String
    }
    
    func searchAlbums(query: String, limit: Int = 10) async throws -> [Album] {
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return []
        }
        let urlString = "https://musicbrainz.org/ws/2/release/?query=\(encodedQuery)&fmt=json&limit=\(limit)"
        guard let url = URL(string: urlString) else { return [] }
        var request = URLRequest(url: url)
        request.setValue("SnareApp/1.0 (your@email.com)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(MusicBrainzAlbumSearchResponse.self, from: data)
        
        // Process releases with concurrent artwork checks
        return await withTaskGroup(of: Album.self) { group in
            var albums: [Album] = []
            
            for release in response.releases {
                group.addTask {
                    // Check if Cover Art Archive has artwork before using it
                    let albumArtUrl = await self.getCoverArtUrl(for: release.id, artist: release.artistCredit?.first?.name ?? "Unknown Artist", album: release.title)
                    
                    return Album(
                        id: UUID(),
                        title: release.title,
                        artist: release.artistCredit?.first?.name ?? "Unknown Artist",
                        artworkUrl: albumArtUrl,
                        releaseDate: nil, // Could parse from release.date
                        totalTracks: nil,
                        genres: nil,
                        createdAt: Date(),
                        appleMusicId: nil,
                        spotifyId: nil,
                        previewUrl: nil,
                        externalUrls: ["musicbrainz": "https://musicbrainz.org/release/\(release.id)"]
                    )
                }
            }
            
            for await album in group {
                albums.append(album)
            }
            
            return albums
        }
    }
    
    private func getCoverArtUrl(for releaseId: String, artist: String, album: String) async -> String {
        let coverArtUrl = "https://coverartarchive.org/release/\(releaseId)/front-250"
        
        // Quick check if the Cover Art Archive has this image
        do {
            let url = URL(string: coverArtUrl)!
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"  // Just check if it exists
            request.timeoutInterval = 5.0  // Quick timeout
            
            let (_, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                print("✅ Cover Art Archive has artwork for: \(album)")
                return coverArtUrl
            } else {
                print("❌ Cover Art Archive missing artwork for: \(album) (status: \((response as? HTTPURLResponse)?.statusCode ?? 0))")
            }
        } catch {
            print("❌ Cover Art Archive check failed for: \(album) - \(error.localizedDescription)")
        }
        
        // Fallback to a placeholder with album initial
        let displayText = album.isEmpty ? "♪" : String(album.prefix(2)).uppercased()
        let encodedText = displayText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "♪"
        
        // Use the same reliable placeholder service
        return "https://images.placeholders.dev/300x300?text=\(encodedText)&bgColor=%234f46e5&textColor=%23ffffff"
    }
    
    /// Get album artwork URL directly without full album object creation
    /// Used for cross-user compatible album art in AppleMusicService and SpotifyService
    func getArtworkUrl(artist: String, album: String) async -> String {
        let query = "artist:\"\(artist)\" AND release:\"\(album)\""
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return createFallbackArtwork(album: album)
        }
        
        let urlString = "https://musicbrainz.org/ws/2/release/?query=\(encodedQuery)&fmt=json&limit=1"
        guard let url = URL(string: urlString) else { 
            return createFallbackArtwork(album: album) 
        }
        
        var request = URLRequest(url: url)
        request.setValue("SnareApp/1.0 (your@email.com)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10.0
        
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(MusicBrainzAlbumSearchResponse.self, from: data)
            
            if let release = response.releases.first {
                return await getCoverArtUrl(for: release.id, artist: artist, album: album)
            }
        } catch {
            print("MusicBrainz artwork lookup failed for \(artist) - \(album): \(error)")
        }
        
        return createFallbackArtwork(album: album)
    }
    
    /// Create consistent fallback artwork using the same logic as getCoverArtUrl
    private func createFallbackArtwork(album: String) -> String {
        let displayText = album.isEmpty ? "♪" : String(album.prefix(2)).uppercased()
        let encodedText = displayText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "♪"
        return "https://images.placeholders.dev/300x300?text=\(encodedText)&bgColor=%234f46e5&textColor=%23ffffff"
    }
} 