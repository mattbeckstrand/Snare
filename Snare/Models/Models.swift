import Foundation
import SwiftUI

// MARK: - Authentication Models

struct Session: Codable {
    let accessToken: String
    let refreshToken: String
    let user: UserAuth
    
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case user
    }
}

struct UserAuth: Codable {
    let id: String
    let email: String
}

// MARK: - User Models

struct User: Codable, Identifiable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let bio: String?
    let primaryMusicPlatformID: String?
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case bio
        case primaryMusicPlatformID = "primary_music_platform_id"
        case createdAt = "created_at"
    }
}

// MARK: - Music Platform Models

struct MusicPlatform: Codable, Identifiable {
    let id: String
    let name: String
    let iconUrl: String?
    let apiIdentifier: String
    let isActive: Bool
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case iconUrl = "icon_url"
        case apiIdentifier = "api_identifier"
        case isActive = "is_active"
        case createdAt = "created_at"
    }
    
    static let appleMusic = MusicPlatform(
        id: "placeholder-apple-id", 
        name: "Apple Music", 
        iconUrl: nil, 
        apiIdentifier: "apple_music",
        isActive: true,
        createdAt: Date()
    )
    
    static let spotify = MusicPlatform(
        id: "placeholder-spotify-id", 
        name: "Spotify", 
        iconUrl: nil, 
        apiIdentifier: "spotify",
        isActive: true,
        createdAt: Date()
    )
}

struct PlatformConnection: Codable, Identifiable {
    let id: String
    let userID: String
    let platformID: String
    let platform: MusicPlatform?
    let accessToken: String?
    let refreshToken: String?
    let tokenExpiresAt: Date?
    let isActive: Bool
    let createdAt: Date
    let updatedAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case platformID = "platform_id"
        case platform
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenExpiresAt = "token_expires_at"
        case isActive = "is_active"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct FriendConnection: Codable {
    let id: String
    let userID: String
    let friendID: String
    let status: FriendStatus
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case friendID = "friend_id"
        case status
        case createdAt = "created_at"
    }
}

enum FriendStatus: String, Codable {
    case pending
    case accepted
    case rejected
}

// MARK: - Music Models

struct Song: Codable, Identifiable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let duration: Double
    let genre: String
    let releaseDate: Date
    let appleMusicID: String?
    let spotifyID: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case duration
        case genre
        case releaseDate = "release_date"
        case appleMusicID = "apple_music_id"
        case spotifyID = "spotify_id"
    }
}

struct ListeningHistoryEntry: Codable, Identifiable {
    let id: String
    let userID: String
    let songID: String
    let platformID: String?
    let timestamp: Date
    let durationSeconds: Int?
    let source: ListeningSource
    let externalReference: String?
    let user: User?
    let song: Song?
    let platform: MusicPlatform?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case songID = "song_id"
        case platformID = "platform_id"
        case timestamp
        case durationSeconds = "duration_seconds"
        case source
        case externalReference = "external_reference"
        case user
        case song
        case platform
    }
}

struct ListeningActivity: Identifiable, Codable {
    let id: String
    let userID: String
    let song: Song?
    let platformID: String?
    let timestamp: Date
    let user: User?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case song
        case platformID = "platform_id"
        case timestamp
        case user
    }
}

enum ListeningSource: String, Codable {
    case manual
    case imported
    case realtime
}

struct ListeningStats: Codable {
    let topArtists: [ArtistStat]
    let topSongs: [SongStat]
    let topGenres: [GenreStat]
    let totalListeningTime: TimeInterval
    let totalSongsPlayed: Int
    
    enum CodingKeys: String, CodingKey {
        case topArtists = "top_artists"
        case topSongs = "top_songs"
        case topGenres = "top_genres"
        case totalListeningTime = "total_listening_time"
        case totalSongsPlayed = "total_songs_played"
    }
}

struct ArtistStat: Codable, Identifiable {
    var id: String { artistName }
    let artistName: String
    let playCount: Int
    
    enum CodingKeys: String, CodingKey {
        case artistName = "artist_name"
        case playCount = "play_count"
    }
}

struct SongStat: Codable, Identifiable {
    var id: String { songID }
    let songID: String
    let title: String
    let artist: String
    let playCount: Int
    
    enum CodingKeys: String, CodingKey {
        case songID = "song_id"
        case title
        case artist
        case playCount = "play_count"
    }
}

struct GenreStat: Codable, Identifiable {
    var id: String { genre }
    let genre: String
    let playCount: Int
    
    enum CodingKeys: String, CodingKey {
        case genre
        case playCount = "play_count"
    }
}

// MARK: - Community Models

struct Community: Codable, Identifiable {
    let id: String
    let name: String
    let description: String
    let imageUrl: String?
    let memberCount: Int
    let type: CommunityType
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case imageUrl = "image_url"
        case memberCount = "member_count"
        case type
        case createdAt = "created_at"
    }
}

enum CommunityType: String, Codable {
    case artist
    case album
    case genre
    case custom
}

struct CommunityMessage: Codable, Identifiable {
    let id: String
    let userID: String
    let communityID: String
    let content: String
    let timestamp: Date
    let user: User?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case communityID = "community_id"
        case content
        case timestamp
        case user
    }
}

// MARK: - Direct Messaging Models

struct Conversation: Codable, Identifiable {
    let id: String
    let participantIDs: [String]
    let lastMessageID: String?
    let updatedAt: Date
    let createdAt: Date
    
    // Computed property to handle the other user in a 1:1 conversation
    func otherUserID(currentUserID: String) -> String? {
        return participantIDs.first { $0 != currentUserID }
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case participantIDs = "participant_ids"
        case lastMessageID = "last_message_id"
        case updatedAt = "updated_at"
        case createdAt = "created_at"
    }
}

struct DirectMessage: Codable, Identifiable {
    let id: String
    let conversationID: String
    let senderID: String
    let content: String
    let timestamp: Date
    let isRead: Bool
    let sender: User?
    
    enum CodingKeys: String, CodingKey {
        case id
        case conversationID = "conversation_id"
        case senderID = "sender_id"
        case content
        case timestamp
        case isRead = "is_read"
        case sender
    }
}

enum CommunityFilter: String, CaseIterable {
    case all = "All"
    case artist = "Artist"
    case album = "Album"
    case genre = "Genre"
    case custom = "Custom"
} 