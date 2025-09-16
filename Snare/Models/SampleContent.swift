import Foundation

/// Static sample items shown at the top of the Home feed for brand-new users.
struct SampleContent {
    static let sampleUserId = "00000000-0000-0000-0000-000000000000"
    
    static let sampleProfile: Profile = {
        Profile(
            id: "00000000-0000-0000-0000-000000000000",
            username: "snare",
            display_name: "Snare Team",
            avatar_url: "logo_bw", // Reference to local asset
            bio: "Example account to kick-start your feed",
            created_at: nil,
            theme_preference: nil,
            notification_settings: nil,
            privacy_settings: nil,
            website_links: nil,
            name: "Snare",
            provider: nil,
            password: nil
        )
    }()

    static let sampleSong: Song = {
        Song(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            title: "Midnight Groove",
            artist: "The Echoes",
            album: "City Lights",
            albumArtUrl: "https://is5-ssl.mzstatic.com/image/thumb/Music126/v4/aa/bb/cc/cover.jpg/640x640bb.jpg",
            duration: 215,
            genre: "Indie",
            releaseDate: nil,
            createdAt: Date(),
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil,
            artistIDs: nil,
            artistNames: nil,
            about: nil,
            isExplicit: false
        )
    }()
    
    // Additional sample songs for listening history
    static let sampleSongs: [Song] = {
        [
            Song(
                id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                title: "Electric Dreams",
                artist: "Neon Pulse",
                album: "Synthwave Sessions",
                albumArtUrl: "https://is3-ssl.mzstatic.com/image/thumb/Music124/v4/dd/ee/ff/cover.jpg/640x640bb.jpg",
                duration: 195,
                genre: "Electronic",
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil,
                isrc: nil,
                artistIDs: nil,
                artistNames: nil,
                about: nil,
                isExplicit: false
            ),
            Song(
                id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                title: "Ocean Waves",
                artist: "Coastal Vibes",
                album: "Serenity",
                albumArtUrl: "https://is2-ssl.mzstatic.com/image/thumb/Music115/v4/99/aa/bb/cover.jpg/640x640bb.jpg",
                duration: 240,
                genre: "Ambient",
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil,
                isrc: nil,
                artistIDs: nil,
                artistNames: nil,
                about: nil,
                isExplicit: false
            ),
            Song(
                id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
                title: "Coffee Shop Blues",
                artist: "Jazz Collective",
                album: "Morning Moods",
                albumArtUrl: "https://is4-ssl.mzstatic.com/image/thumb/Music116/v4/11/22/33/cover.jpg/640x640bb.jpg",
                duration: 180,
                genre: "Jazz",
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil,
                isrc: nil,
                artistIDs: nil,
                artistNames: nil,
                about: nil,
                isExplicit: false
            )
        ]
    }()

    static let sampleFavorite: UserFavorite = {
        UserFavorite(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            userId: sampleProfile.id,
            itemType: "song",
            itemId: sampleSong.id.uuidString,
            displayOrder: 0,
            createdAt: Date(),
            itemMetadata: nil,
            title: sampleSong.title,
            artist: sampleSong.artist,
            album: sampleSong.album,
            review: "Such a vibe to kick things off!",
            rating: 4.5,
            user: sampleProfile,
            song: sampleSong
        )
    }()

    // Sample listening history for avatar carousel
    static let sampleListeningHistory: [ListeningHistory] = {
        let now = Date()
        let sampleUserUUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
        
        return [
            ListeningHistory(
                id: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!,
                userId: sampleUserUUID,
                songId: sampleSongs[0].id,
                platformId: nil,
                timestamp: now.addingTimeInterval(-3600), // 1 hour ago
                durationSeconds: 195,
                importedAt: now,
                source: "snare_demo",
                externalReference: nil,
                shareType: .discovery,
                shareMessage: "Just found this gem!",
                isPromoted: false,
                user: sampleProfile,
                song: sampleSongs[0],
                platform: nil
            ),
            ListeningHistory(
                id: UUID(uuidString: "66666666-6666-6666-6666-666666666666")!,
                userId: sampleUserUUID,
                songId: sampleSongs[1].id,
                platformId: nil,
                timestamp: now.addingTimeInterval(-7200), // 2 hours ago
                durationSeconds: 240,
                importedAt: now,
                source: "snare_demo",
                externalReference: nil,
                shareType: .favorite,
                shareMessage: "Perfect for relaxing",
                isPromoted: false,
                user: sampleProfile,
                song: sampleSongs[1],
                platform: nil
            ),
            ListeningHistory(
                id: UUID(uuidString: "77777777-7777-7777-7777-777777777777")!,
                userId: sampleUserUUID,
                songId: sampleSongs[2].id,
                platformId: nil,
                timestamp: now.addingTimeInterval(-10800), // 3 hours ago
                durationSeconds: 180,
                importedAt: now,
                source: "snare_demo",
                externalReference: nil,
                shareType: .recommendation,
                shareMessage: "You have to hear this",
                isPromoted: false,
                user: sampleProfile,
                song: sampleSongs[2],
                platform: nil
            )
        ]
    }()
    
    static let items: [FeedItem] = {
        var items: [FeedItem] = []
        // Review
        items.append(.review(sampleFavorite, sampleProfile))
        // Listening history items
        for history in sampleListeningHistory {
            items.append(.listening(history))
        }
        return items
    }()
}