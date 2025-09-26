import Foundation

struct DirectMessage: Identifiable, Codable {
    let id: String
    let conversationId: String
    let senderId: String
    let content: String
    let timestamp: Date
    let isRead: Bool
    // Optional attachment fields
    let messageType: String?
    let attachment: MessageAttachment?

    enum CodingKeys: String, CodingKey {
        case id
        case conversationId
        case senderId
        case content
        case timestamp
        case isRead
        case messageType
        case attachment
    }

    init(id: String, conversationId: String, senderId: String, content: String, timestamp: Date, isRead: Bool, messageType: String? = nil, attachment: MessageAttachment? = nil) {
        self.id = id
        self.conversationId = conversationId
        self.senderId = senderId
        self.content = content
        self.timestamp = timestamp
        self.isRead = isRead
        self.messageType = messageType
        self.attachment = attachment
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.conversationId = try container.decode(String.self, forKey: .conversationId)
        self.senderId = try container.decode(String.self, forKey: .senderId)
        self.content = try container.decode(String.self, forKey: .content)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.isRead = try container.decode(Bool.self, forKey: .isRead)
        self.messageType = try container.decodeIfPresent(String.self, forKey: .messageType)

        if let obj = try? container.decode(MessageAttachment.self, forKey: .attachment) {
            self.attachment = obj
        } else if let jsonString = try? container.decode(String.self, forKey: .attachment) {
            if let data = jsonString.data(using: .utf8) {
                self.attachment = try? JSONDecoder().decode(MessageAttachment.self, from: data)
            } else {
                self.attachment = nil
            }
        } else {
            self.attachment = nil
        }
    }
}

// MARK: - Message Attachment Models
struct MessageAttachment: Codable {
    let song: AttachedSong?
    let review: AttachedReview?
    let album: AttachedAlbum?
    let artist: AttachedArtist?
}

struct AttachedSong: Codable {
    let id: String?
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String

    func toSong() -> Song {
        let uuid = UUID(uuidString: id ?? "") ?? UUID()
        return Song(
            id: uuid,
            title: title,
            artist: artist,
            album: album,
            albumArtUrl: albumArtUrl,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: Date(),
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
    }
}

struct AttachedReview: Codable {
    let id: String
    let itemType: String
    let title: String?
    let artist: String?
    let album: String?
    let artworkUrl: String?
    let rating: Double?
    let snippet: String?
}

struct AttachedAlbum: Codable {
    let id: String?
    let title: String
    let artist: String
    let artworkUrl: String
    let appleMusicId: String?
    let spotifyId: String?

    func toAlbum() -> Album {
        let uuid = UUID(uuidString: id ?? "") ?? UUID()
        return Album(
            id: uuid,
            title: title,
            artist: artist,
            artworkUrl: artworkUrl,
            releaseDate: nil,
            totalTracks: nil,
            genres: nil,
            createdAt: Date(),
            appleMusicId: appleMusicId,
            spotifyId: spotifyId,
            previewUrl: nil,
            externalUrls: nil
        )
    }
}

struct AttachedArtist: Codable {
    let id: String
    let name: String
    let artworkURL: String?
}