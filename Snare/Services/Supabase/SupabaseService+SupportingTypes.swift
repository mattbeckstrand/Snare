import Foundation

// MARK: - Supporting Data Structures

struct FavoriteSongRecord: Codable {
    let id: String
    let userId: String
    let songId: String
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let appleMusicId: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case songId = "song_id"
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case appleMusicId = "apple_music_id"
    }
}

// Helper to wrap Encodable for type-erased encoding
struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void
    init(_ encodable: Encodable) {
        self._encode = encodable.encode
    }
    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}

enum DataExportError: Error {
    case notAuthenticated
    case exportFailed(Error)
}

enum DatabaseError: Error {
    case updateFailed(String)
}

struct Genre: Identifiable, Decodable {
    let id: UUID
    let name: String
    let popularity: Int
}

struct ReviewLike: Codable {
    let id: UUID
    let userId: UUID
    let reviewId: UUID
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case reviewId = "review_id"
        case createdAt = "created_at"
    }
}

struct ReviewLikeInsert: Codable {
    let user_id: String
    let review_id: String
}

struct MostLikedReview: Codable {
    let review: UserFavorite
    let song: Song
    let likeCount: Int
}

// MARK: - Date Extension

extension Date {
    var iso8601: String {
        let formatter = ISO8601DateFormatter()
        return formatter.string(from: self)
    }
}

