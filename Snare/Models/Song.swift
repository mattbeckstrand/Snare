import Foundation

public struct Song: Identifiable, Codable, Hashable {
    public let id: UUID
    public let title: String
    public let artist: String                    // Display convenience (first artist)
    public let album: String
    public let albumArtUrl: String
    public let duration: Double
    public let genre: String?
    public let releaseDate: Date?
    public let createdAt: Date
    public let spotifyId: String?
    public let appleMusicId: String?
    public let previewUrl: String?
    public let externalUrls: [String: String]?
    public let playedAt: Date?
    public let isrc: String?
    // NEW: richer artist metadata
    public let artistIDs: [String]?
    public let artistNames: [String]?
    // Explicit content flag if known (from platforms or DB)
    public let isExplicit: Bool?
    
    public var about: String?
    
    public var artworkURL: URL? {
        if albumArtUrl.hasPrefix("http") {
            return URL(string: albumArtUrl)
        }
        return nil
    }
    
    public enum CodingKeys: String, CodingKey {
        case id
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case duration
        case genre
        case releaseDate = "release_date"
        case createdAt = "created_at"
        case spotifyId = "spotify_id"
        case appleMusicId = "apple_music_id"
        case previewUrl = "preview_url"
        case externalUrls = "external_urls"
        case playedAt = "played_at"
        case isrc
        case artistIDs = "artist_ids"
        case artistNames = "artist_names"
        case about
        case isExplicit = "is_explicit"
    }

    public init(id: UUID, title: String, artist: String, album: String, albumArtUrl: String, duration: Double, genre: String?, releaseDate: Date?, createdAt: Date, spotifyId: String?, appleMusicId: String?, previewUrl: String?, externalUrls: [String : String]?, playedAt: Date?, isrc: String?, artistIDs: [String]? = nil, artistNames: [String]? = nil, about: String? = nil, isExplicit: Bool? = nil) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.albumArtUrl = albumArtUrl
        self.duration = duration
        self.genre = genre
        self.releaseDate = releaseDate
        self.createdAt = createdAt
        self.spotifyId = spotifyId
        self.appleMusicId = appleMusicId
        self.previewUrl = previewUrl
        self.externalUrls = externalUrls
        self.playedAt = playedAt
        self.isrc = isrc
        self.artistIDs = artistIDs
        self.artistNames = artistNames
        self.about = about
        self.isExplicit = isExplicit
    }
} 