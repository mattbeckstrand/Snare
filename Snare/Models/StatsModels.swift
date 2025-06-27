import Foundation

struct SongWithPlays: Identifiable, Codable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let playCount: Int

    enum CodingKeys: String, CodingKey {
        case id = "song_id"
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case playCount = "play_count"
    }
}

struct AlbumWithPlays: Identifiable, Codable {
    let id = UUID()
    let album: String?
    let artist: String?
    let artworkUrl: String
    let playCount: Int

    enum CodingKeys: String, CodingKey {
        case album
        case artist
        case artworkUrl = "artwork_url"
        case playCount = "play_count"
    }
    
    var albumDisplay: String { album ?? "Unknown Album" }
    var artistDisplay: String { artist ?? "Unknown Artist" }
}

struct ArtistWithPlays: Identifiable, Codable {
    var id: String { artist ?? "unknown" }
    let artist: String?
    let playCount: Int

    enum CodingKeys: String, CodingKey {
        case artist
        case playCount = "play_count"
    }
    
    var artistDisplay: String { artist ?? "Unknown Artist" }
}

enum StatsListItem: Identifiable {
    case song(SongWithPlays)
    case album(AlbumWithPlays)
    case artist(ArtistWithPlays)

    var id: UUID {
        switch self {
        case .song(let song): return UUID(uuidString: song.id) ?? UUID()
        case .album(let album): return album.id
        case .artist(let artist): return UUID(uuidString: artist.id) ?? UUID()
        }
    }
} 