import Foundation

struct SongWithPlays: Identifiable {
    let id: UUID
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let playCount: Int
}

struct AlbumWithPlays: Identifiable {
    let id: UUID = UUID()
    let title: String
    let artist: String
    let artworkUrl: String
    let playCount: Int
}

struct ArtistWithPlays: Identifiable {
    let id: UUID = UUID()
    let name: String
    let playCount: Int
} 