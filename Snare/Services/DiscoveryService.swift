import Foundation

@MainActor
class DiscoveryService: ObservableObject {
    static let shared = DiscoveryService()
    private let client = SupabaseService.shared.client

    private init() {}

    func createDiscovery(
        userId: String,
        itemType: String,
        itemId: String,
        title: String?,
        artist: String?,
        album: String?,
        message: String?,
        metadata: String?
    ) async throws {
        let discovery = [
            "user_id": userId,
            "item_type": itemType,
            "item_id": itemId,
            "title": title ?? "",
            "artist": artist ?? "",
            "album": album ?? "",
            "message": message ?? "",
            "metadata": metadata ?? ""
        ]
        _ = try await client
            .from("discoveries")
            .insert(discovery)
            .execute()
    }

    func fetchDiscoveries(limit: Int = 50, offset: Int = 0) async throws -> [Discovery] {
        try await client
            .from("discoveries")
            .select("*, user:profiles(*)")
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
    }

    func fetchDiscoveriesForUser(userId: String, limit: Int = 50, offset: Int = 0) async throws -> [Discovery] {
        try await client
            .from("discoveries")
            .select("*, user:profiles(*)")
            .eq("user_id", value: userId)
            .order("created_at", ascending: false)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
    }
    
    func fetchLatestDiscovery(for userId: String) async -> Discovery? {
        do {
            let discoveries: [Discovery] = try await client
                .from("discoveries")
                .select("*, user:profiles(*)")
                .eq("user_id", value: userId)
                .order("created_at", ascending: false)
                .limit(1)
                .execute()
                .value
            return discoveries.first
        } catch {
            print("Failed to fetch latest discovery for user \(userId): \(error)")
            return nil
        }
    }
    
    func fetchPopularAlbums(limit: Int = 20) async throws -> [Album] {
        print("🔄 Starting to fetch popular albums...")
        
        // Fetch from both services
        async let spotifyAlbums = try await SpotifyService.shared.fetchPopularAlbums(limit: limit)
        async let appleMusicAlbums = try await AppleMusicService.shared.fetchPopularAlbums(limit: limit)
        
        var allAlbums: [Album] = []
        
        do {
            let spotify = try await spotifyAlbums
            allAlbums.append(contentsOf: spotify)
            print("🎵 Spotify returned \(spotify.count) popular albums")
        } catch {
            print("❌ Spotify popular albums failed: \(error)")
        }
        
        do {
            let appleMusic = try await appleMusicAlbums
            allAlbums.append(contentsOf: appleMusic)
            print("📱 Apple Music returned \(appleMusic.count) popular albums")
        } catch {
            print("❌ Apple Music popular albums failed: \(error)")
        }
        
        print("🔗 Combined popular albums: \(allAlbums.count)")
        
        // Remove duplicates and limit results
        let uniqueAlbums = allAlbums.removingDuplicates { $0.title == $1.title && $0.artist == $1.artist }
        let finalAlbums = Array(uniqueAlbums.prefix(limit))
        
        print("📋 Final popular albums to show: \(finalAlbums.count)")
        print("✅ Popular albums updated: \(finalAlbums.count) albums")
        
        return finalAlbums
    }
    
    func fetchNewReleases(limit: Int = 20) async throws -> [Album] {
        print("🔄 Starting to fetch new releases...")
        
        // Fetch from both services
        async let spotifyAlbums = try await SpotifyService.shared.fetchNewReleases(limit: limit)
        async let appleMusicAlbums = try await AppleMusicService.shared.fetchNewReleases(limit: limit)
        
        var allAlbums: [Album] = []
        
        do {
            let spotify = try await spotifyAlbums
            allAlbums.append(contentsOf: spotify)
            print("🎵 Spotify returned \(spotify.count) new releases")
        } catch {
            print("❌ Spotify new releases failed: \(error)")
        }
        
        do {
            let appleMusic = try await appleMusicAlbums
            allAlbums.append(contentsOf: appleMusic)
            print("📱 Apple Music returned \(appleMusic.count) new releases")
        } catch {
            print("❌ Apple Music new releases failed: \(error)")
        }
        
        print("🔗 Combined new releases: \(allAlbums.count)")
        
        // Remove duplicates and sort by release date
        let uniqueAlbums = allAlbums.removingDuplicates { $0.title.lowercased() == $1.title.lowercased() && $0.artist.lowercased() == $1.artist.lowercased() }
        let sortedAlbums = uniqueAlbums.sorted { 
            ($0.releaseDate ?? Date.distantPast) > ($1.releaseDate ?? Date.distantPast) 
        }
        let finalAlbums = Array(sortedAlbums.prefix(limit))
        
        print("📋 Final new releases to show: \(finalAlbums.count)")
        print("✅ New releases updated: \(finalAlbums.count) albums")
        
        return finalAlbums
    }
} 