import Foundation

// MARK: - UserFavorite Conversion Extensions
extension UserFavorite {
    
    /// Converts a UserFavorite to a Song object
    /// Uses the UserFavorite's itemId as the Song's ID for consistency
    /// Returns nil if required fields (title, artist, album) are missing
    func toSong() -> Song? {
        guard let title = self.title,
              let artist = self.artist,
              let album = self.album else { 
            return nil 
        }
        
        // Extract album art URL from metadata if available
        var albumArtUrl = ""
        if let metadata = self.itemMetadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let artUrl = json["albumArtUrl"] as? String {
            albumArtUrl = artUrl
            print("[ShareCard][toSong] Extracted albumArtUrl from metadata: \(artUrl.prefix(80))")
        } else {
            print("[ShareCard][toSong] No albumArtUrl found in itemMetadata for review id=\(self.id)")
        }
        
        let song = Song(
            id: UUID(uuidString: self.itemId) ?? UUID(),
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: self.createdAt,
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
        

        return song
    }
    
    /// Converts a UserFavorite to an Album object
    /// Uses the UserFavorite's itemId as the Album's ID for consistency
    /// Returns nil if required fields (title, artist) are missing
    func toAlbum() -> Album? {
        guard let title = self.title,
              let artist = self.artist else { return nil }
        
        // Extract artwork URL from metadata if available
        var artworkUrl = ""
        if let metadata = self.itemMetadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let artUrl = json["artworkUrl"] as? String {
            artworkUrl = artUrl
            print("[ShareCard][toAlbum] Extracted artworkUrl from metadata: \(artUrl.prefix(80))")
        } else {
            print("[ShareCard][toAlbum] No artworkUrl found in itemMetadata for review id=\(self.id)")
        }
        
        return Album(
            id: UUID(uuidString: self.itemId) ?? UUID(),
            title: title,
            artist: artist,
            artworkUrl: artworkUrl,
            releaseDate: nil,
            totalTracks: nil,
            genres: nil,
            createdAt: self.createdAt,
            appleMusicId: nil,
            spotifyId: nil,
            previewUrl: nil,
            externalUrls: nil
        )
    }
} 