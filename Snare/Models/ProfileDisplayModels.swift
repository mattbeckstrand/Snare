import Foundation

// Data structure for displaying listening history with play counts
struct ListeningHistoryDisplayItem: Identifiable {
    let id: UUID
    let song: Song
    let playCount: Int
    let lastPlayed: Date
    let source: String
}

// Enhanced data structures for different content types
struct SongDisplayItem: Identifiable {
    let id: UUID
    let song: Song
    let playCount: Int
    let lastPlayed: Date
    let sources: Set<String>
}

struct AlbumDisplayItem: Identifiable, Codable, Equatable {
    let id: UUID
    let albumName: String
    let artistName: String
    let playCount: Int
    let lastPlayed: Date
    let albumArtUrl: String
    let sources: Set<String>
}

struct ArtistDisplayItem: Identifiable, Codable, Equatable {
    let id: UUID
    let artistName: String
    let playCount: Int
    let lastPlayed: Date
    let topSong: String
    let sources: Set<String>
}

// Time period filters
enum TimePeriod: String, CaseIterable {
    case allTime = "All Time"
    case thisYear = "This Year"
    case thisMonth = "This Month"
}

// Content type filters
enum ContentType: String, CaseIterable {
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
} 