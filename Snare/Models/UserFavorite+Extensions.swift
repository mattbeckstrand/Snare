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
        let albumArtUrl = MetadataParser.extractArtworkUrl(from: self.itemMetadata) ?? ""
        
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
        let artworkUrl = MetadataParser.extractArtworkUrl(from: self.itemMetadata) ?? ""
        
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

    /// True when a review contains meaningful user-authored content.
    var hasMeaningfulContent: Bool {
        let hasReviewText = review?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let hasPositiveRating = (rating ?? 0) > 0
        return hasReviewText || hasPositiveRating
    }

    /// True when a review has text or any rating signal (including 0).
    var hasAnyReviewSignal: Bool {
        let hasReviewText = review?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        return hasReviewText || rating != nil
    }

    /// True when the review metadata indicates it is a discovery share.
    var isDiscoveryShare: Bool {
        guard let metadata = itemMetadata,
              let data = metadata.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let shareType = json["share_type"] as? String else {
            return false
        }
        return shareType == "discovery"
    }
} 
