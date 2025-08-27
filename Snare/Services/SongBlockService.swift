import Foundation
import Supabase
import SwiftUI

@MainActor
class SongBlockService: ObservableObject {
    static let shared = SongBlockService()
    
    @Published var isLoading = false
    @Published var error: String?
    
    private let client: SupabaseClient
    private let cacheService = CacheService.shared
    
    // Cache keys
    private let blockedSongsCacheKey = "blocked_songs_"
    private let blockStatusCacheKey = "song_block_status_"
    
    // Cache durations
    private let blockedSongsTTL: TimeInterval = 300 // 5 minutes
    private let blockStatusTTL: TimeInterval = 600 // 10 minutes
    
    private init() {
        self.client = SupabaseService.shared.client
    }
    
    // MARK: - Block Operations
    
    /// Block a song from counting in listening history
    /// - Parameters:
    ///   - userId: The ID of the user doing the blocking
    ///   - songId: The ID of the song being blocked
    func blockSong(userId: UUID, songId: UUID) async throws {
        isLoading = true
        defer { isLoading = false }
        
        struct BlockData: Encodable {
            let user_id: String
            let song_id: String
        }
        
        let blockData = BlockData(
            user_id: userId.uuidString,
            song_id: songId.uuidString
        )
        
        do {
            try await client.database
                .from("blocked_songs")
                .insert(blockData)
                .execute()
            
            // Clear relevant caches
            clearBlockCaches(for: userId)
        } catch {
            // Check for duplicate key error
            let errorMessage = error.localizedDescription.lowercased()
            if errorMessage.contains("duplicate key") || errorMessage.contains("already exists") {
                throw SongBlockError.alreadyBlocked
            }
            throw error
        }
    }
    
    /// Unblock a song
    /// - Parameters:
    ///   - userId: The ID of the user doing the unblocking
    ///   - songId: The ID of the song being unblocked
    func unblockSong(userId: UUID, songId: UUID) async throws {
        isLoading = true
        defer { isLoading = false }
        
        do {
            try await client.database
                .from("blocked_songs")
                .delete()
                .eq("user_id", value: userId.uuidString)
                .eq("song_id", value: songId.uuidString)
                .execute()
            
            // Clear relevant caches
            clearBlockCaches(for: userId)
        } catch {
            throw error
        }
    }
    
    /// Get all songs blocked by a specific user
    /// - Parameter userId: The ID of the user whose blocked songs to retrieve
    /// - Returns: Array of blocked song IDs
    func getBlockedSongs(for userId: UUID) async throws -> [UUID] {
        // Try cache first
        let cacheKey = "\(blockedSongsCacheKey)\(userId.uuidString)"
        if let cached: [UUID] = cacheService.load(type: [UUID].self, for: cacheKey, ttl: blockedSongsTTL) {
            return cached
        }
        
        do {
            let blockedIds: [BlockedSongResponse] = try await client.database
                .from("blocked_songs")
                .select("song_id")
                .eq("user_id", value: userId.uuidString)
                .execute()
                .value
            
            let blockedSongIds = blockedIds.compactMap { UUID(uuidString: $0.song_id) }
            
            // Cache the results
            cacheService.save(object: blockedSongIds, for: cacheKey)
            
            return blockedSongIds
        } catch {
            throw error
        }
    }
    
    /// Check if a song is blocked by a user
    /// - Parameters:
    ///   - userId: The ID of the user who might be blocking
    ///   - songId: The ID of the song that might be blocked
    /// - Returns: True if the song is blocked
    func isSongBlocked(by userId: UUID, songId: UUID) async throws -> Bool {
        // Try cache first
        let cacheKey = "\(blockStatusCacheKey)\(userId.uuidString)_\(songId.uuidString)"
        if let cached: Bool = cacheService.load(type: Bool.self, for: cacheKey, ttl: blockStatusTTL) {
            return cached
        }
        
        do {
            let blocks: [BlockResponse] = try await client.database
                .from("blocked_songs")
                .select("id")
                .eq("user_id", value: userId.uuidString)
                .eq("song_id", value: songId.uuidString)
                .execute()
                .value
            let isBlocked = !blocks.isEmpty
            
            // Cache the result
            cacheService.save(object: isBlocked, for: cacheKey)
            
            return isBlocked
        } catch {
            throw error
        }
    }
    
    // MARK: - Cache Management
    
    private func clearBlockCaches(for userId: UUID) {
        // Clear blocked songs cache
        let blockedSongsKey = "\(blockedSongsCacheKey)\(userId.uuidString)"
        cacheService.remove(for: blockedSongsKey)
        
        // Note: We can't efficiently clear all block status caches without getAllKeys()
        // The cache will expire naturally based on TTL, or we can implement a more
        // sophisticated approach if needed in the future
    }
}

// MARK: - Response Models

private struct BlockedSongResponse: Codable {
    let song_id: String
}

private struct BlockResponse: Codable {
    let id: String
}

// MARK: - Block Errors

enum SongBlockError: LocalizedError {
    case alreadyBlocked
    case songNotFound
    
    var errorDescription: String? {
        switch self {
        case .alreadyBlocked:
            return "This song is already blocked"
        case .songNotFound:
            return "Song not found"
        }
    }
}
