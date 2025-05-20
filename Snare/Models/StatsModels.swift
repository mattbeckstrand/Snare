import Foundation

struct SongWithPlays: Identifiable, Decodable {
    let id: UUID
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

struct AlbumWithPlays: Identifiable, Decodable {
    let id = UUID()
    let title: String
    let artist: String
    let artworkUrl: String
    let playCount: Int

    enum CodingKeys: String, CodingKey {
        case title = "album"
        case artist
        case artworkUrl = "artwork_url"
        case playCount = "play_count"
    }
}

struct ArtistWithPlays: Identifiable, Decodable {
    let id = UUID()
    let name: String
    let playCount: Int

    enum CodingKeys: String, CodingKey {
        case name = "artist"
        case playCount = "play_count"
    }
} 