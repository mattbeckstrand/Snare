import Foundation

final class MusicBrainzAlbumService {
    static let shared = MusicBrainzAlbumService()
    private init() {}
    
    // Make response structure optional to handle API inconsistencies
    struct MusicBrainzAlbumSearchResponse: Codable {
        let releases: [MusicBrainzRelease]?
        let error: String?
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
        request.timeoutInterval = 15.0
        
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(MusicBrainzAlbumSearchResponse.self, from: data)
            
            guard let releases = response.releases, !releases.isEmpty else {
                print("⚠️ MusicBrainz returned no releases for query: \(query)")
                return []
            }
            
            // Process releases with concurrent artwork checks
            return await withTaskGroup(of: Album.self) { group in
                var albums: [Album] = []
                
                for release in releases {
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
        } catch {
            print("❌ MusicBrainz album search failed for query '\(query)': \(error)")
            return []
        }
    }
    
    private func getCoverArtUrl(for releaseId: String, artist: String, album: String) async -> String {
        let coverArtUrl = "https://coverartarchive.org/release/\(releaseId)/front-250"
        
        // Quick check if the Cover Art Archive has this image
        do {
            let url = URL(string: coverArtUrl)!
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"  // Just check if it exists
            request.timeoutInterval = 8.0
            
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
        
        // Fallback to iTunes Search API (more reliable than placeholder services)
        let iTunesUrl = await getiTunesArtwork(artist: artist, album: album)
        if !iTunesUrl.isEmpty {
            return iTunesUrl
        }
        
        // Final fallback to local placeholder
        return createLocalPlaceholder(album: album)
    }
    
    /// Get album artwork URL directly without full album object creation
    /// Used for cross-user compatible album art in AppleMusicService and SpotifyService
    func getArtworkUrl(artist: String, album: String) async -> String {
        // First try MusicBrainz + Cover Art Archive
        let query = "artist:\"\(artist)\" AND release:\"\(album)\""
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return await getFallbackArtwork(artist: artist, album: album)
        }
        
        let urlString = "https://musicbrainz.org/ws/2/release/?query=\(encodedQuery)&fmt=json&limit=1"
        guard let url = URL(string: urlString) else { 
            return await getFallbackArtwork(artist: artist, album: album)
        }
        
        var request = URLRequest(url: url)
        request.setValue("SnareApp/1.0 (your@email.com)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 12.0
        
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(MusicBrainzAlbumSearchResponse.self, from: data)
            
            if let releases = response.releases, let release = releases.first {
                let artworkUrl = await getCoverArtUrl(for: release.id, artist: artist, album: album)
                return artworkUrl
            } else {
                print("⚠️ MusicBrainz returned no releases for \(artist) - \(album)")
            }
        } catch {
            print("❌ MusicBrainz artwork lookup failed for \(artist) - \(album): \(error)")
        }
        
        return await getFallbackArtwork(artist: artist, album: album)
    }
    
    /// Comprehensive fallback system
    private func getFallbackArtwork(artist: String, album: String) async -> String {
        // Try iTunes Search API
        let iTunesUrl = await getiTunesArtwork(artist: artist, album: album)
        if !iTunesUrl.isEmpty {
            return iTunesUrl
        }
        
        // Final fallback to local placeholder
        return createLocalPlaceholder(album: album)
    }
    
    /// iTunes Search API fallback (public, no auth required, cross-user compatible)
    private func getiTunesArtwork(artist: String, album: String) async -> String {
        let query = "\(artist) \(album)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return ""
        }
        
        let urlString = "https://itunes.apple.com/search?term=\(encodedQuery)&media=music&entity=album&limit=1"
        guard let url = URL(string: urlString) else { return "" }
        
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let result = results.first,
               let artworkUrl = result["artworkUrl100"] as? String {
                
                // Convert to higher resolution
                let highResUrl = artworkUrl.replacingOccurrences(of: "100x100bb.jpg", with: "300x300bb.jpg")
                print("✅ iTunes Search found artwork for: \(album)")
                return highResUrl
            }
        } catch {
            print("❌ iTunes Search failed for \(artist) - \(album): \(error)")
        }
        
        return ""
    }
    
    /// Create local placeholder instead of relying on external services
    private func createLocalPlaceholder(album: String) -> String {
        // Return a data URL for a simple colored square with text
        let displayText = album.isEmpty ? "♪" : String(album.prefix(2)).uppercased()
        
        // Generate a consistent color based on album name
        let colors = ["4f46e5", "7c3aed", "db2777", "dc2626", "ea580c", "059669", "0891b2", "1d4ed8"]
        let colorIndex = abs(album.hashValue) % colors.count
        let bgColor = colors[colorIndex]
        
        // Create a simple SVG data URL (more reliable than external services)
        let svgString = """
        <svg width="300" height="300" xmlns="http://www.w3.org/2000/svg">
            <rect width="300" height="300" fill="#\(bgColor)"/>
            <text x="150" y="170" font-family="Arial, sans-serif" font-size="48" font-weight="bold" 
                  text-anchor="middle" fill="white">\(displayText)</text>
        </svg>
        """
        
        if let svgData = svgString.data(using: .utf8) {
            let base64 = svgData.base64EncodedString()
            return "data:image/svg+xml;base64,\(base64)"
        }
        
        // Ultimate fallback - empty string will show system placeholder
        return ""
    }
} 