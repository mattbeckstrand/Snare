import Foundation
import Supabase
import SwiftUI

@MainActor
class BlockService: ObservableObject {
    static let shared = BlockService()
    
    @Published var isLoading = false
    @Published var error: String?
    
    private let client: SupabaseClient
    private let cacheService = CacheService.shared
    
    // Cache keys
    private let blockedUsersCacheKey = "blocked_users_"
    private let blockStatusCacheKey = "block_status_"
    
    // Cache durations
    private let blockedUsersTTL: TimeInterval = 300 // 5 minutes
    private let blockStatusTTL: TimeInterval = 600 // 10 minutes
    
    private init() {
        self.client = SupabaseService.shared.client
    }
    
    // MARK: - Block Operations
    
    /// Block a user
    /// - Parameters:
    ///   - blockerId: The ID of the user doing the blocking
    ///   - blockedId: The ID of the user being blocked
    func blockUser(blockerId: UUID, blockedId: UUID) async throws {
        isLoading = true
        defer { isLoading = false }
        
        // Prevent self-blocking
        guard blockerId != blockedId else {
            throw BlockError.cannotBlockSelf
        }
        
        struct BlockData: Encodable {
            let blocker_id: String
            let blocked_id: String
        }
        
        let blockData = BlockData(
            blocker_id: blockerId.uuidString,
            blocked_id: blockedId.uuidString
        )
        
        do {
            try await client.database
                .from("user_blocks")
                .insert(blockData)
                .execute()
            
            // Clear relevant caches
            clearBlockCaches(for: blockerId)
            
            print("[BlockService] Successfully blocked user \(blockedId)")
        } catch {
            // Check for duplicate key error
            let errorMessage = error.localizedDescription.lowercased()
            if errorMessage.contains("duplicate key") || errorMessage.contains("already exists") {
                throw BlockError.alreadyBlocked
            }
            throw error
        }
    }
    
    /// Unblock a user
    /// - Parameters:
    ///   - blockerId: The ID of the user doing the unblocking
    ///   - blockedId: The ID of the user being unblocked
    func unblockUser(blockerId: UUID, blockedId: UUID) async throws {
        isLoading = true
        defer { isLoading = false }
        
        do {
            try await client.database
                .from("user_blocks")
                .delete()
                .eq("blocker_id", value: blockerId.uuidString)
                .eq("blocked_id", value: blockedId.uuidString)
                .execute()
            
            // Clear relevant caches
            clearBlockCaches(for: blockerId)
            
            print("[BlockService] Successfully unblocked user \(blockedId)")
        } catch {
            throw error
        }
    }
    
    /// Get all users blocked by a specific user
    /// - Parameter userId: The ID of the user whose blocks to retrieve
    /// - Returns: Array of blocked user profiles
    func getBlockedUsers(for userId: UUID) async throws -> [Profile] {
        // Try cache first
        let cacheKey = "\(blockedUsersCacheKey)\(userId.uuidString)"
        if let cached: [Profile] = cacheService.load(type: [Profile].self, for: cacheKey, ttl: blockedUsersTTL) {
            return cached
        }
        
        do {
            let blockedIds: [BlockedUserResponse] = try await client.database
                .from("user_blocks")
                .select("blocked_id")
                .eq("blocker_id", value: userId.uuidString)
                .execute()
                .value
            
            // Fetch profiles for blocked users
            var blockedProfiles: [Profile] = []
            for blockedUser in blockedIds {
                if let profile = try? await ProfileService.shared.fetchUserProfile(userId: blockedUser.blocked_id) {
                    blockedProfiles.append(profile)
                }
            }
            
            // Cache the results
            cacheService.save(object: blockedProfiles, for: cacheKey)
            
            return blockedProfiles
        } catch {
            throw error
        }
    }
    
    /// Check if a user is blocked by another user
    /// - Parameters:
    ///   - blockerId: The ID of the user who might be doing the blocking
    ///   - blockedId: The ID of the user who might be blocked
    /// - Returns: True if the user is blocked
    func isUserBlocked(by blockerId: UUID, blockedId: UUID) async throws -> Bool {
        // Try cache first
        let cacheKey = "\(blockStatusCacheKey)\(blockerId.uuidString)_\(blockedId.uuidString)"
        if let cached: Bool = cacheService.load(type: Bool.self, for: cacheKey, ttl: blockStatusTTL) {
            return cached
        }
        
        do {
            let blocks: [BlockResponse] = try await client.database
                .from("user_blocks")
                .select("id")
                .eq("blocker_id", value: blockerId.uuidString)
                .eq("blocked_id", value: blockedId.uuidString)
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
    
    /// Check if there's a mutual block between two users
    /// - Parameters:
    ///   - userId1: First user ID
    ///   - userId2: Second user ID
    /// - Returns: True if either user has blocked the other
    func isMutualBlock(userId1: UUID, userId2: UUID) async throws -> Bool {
        async let block1 = isUserBlocked(by: userId1, blockedId: userId2)
        async let block2 = isUserBlocked(by: userId2, blockedId: userId1)
        
        let (user1BlockedUser2, user2BlockedUser1) = try await (block1, block2)
        return user1BlockedUser2 || user2BlockedUser1
    }
    
    /// Get users who have blocked the current user (for privacy purposes)
    /// - Parameter userId: The ID of the user to check
    /// - Returns: Array of user IDs who have blocked this user
    func getUsersWhoBlockedMe(userId: UUID) async throws -> [UUID] {
        do {
            let blockers: [BlockerResponse] = try await client.database
                .from("user_blocks")
                .select("blocker_id")
                .eq("blocked_id", value: userId.uuidString)
                .execute()
                .value
            return blockers.compactMap { UUID(uuidString: $0.blocker_id) }
        } catch {
            throw error
        }
    }
    
    // MARK: - Cache Management
    
    private func clearBlockCaches(for userId: UUID) {
        // Clear blocked users cache
        let blockedUsersKey = "\(blockedUsersCacheKey)\(userId.uuidString)"
        cacheService.remove(for: blockedUsersKey)
        
        // Clear block status caches (this is more complex as we need to clear all combinations)
        // For now, we'll let them expire naturally
    }
}

// MARK: - Response Models

private struct BlockedUserResponse: Codable {
    let blocked_id: String
}

private struct BlockResponse: Codable {
    let id: String
}

private struct BlockerResponse: Codable {
    let blocker_id: String
}

// MARK: - Block Errors

enum BlockError: LocalizedError {
    case cannotBlockSelf
    case alreadyBlocked
    case userNotFound
    
    var errorDescription: String? {
        switch self {
        case .cannotBlockSelf:
            return "You cannot block yourself"
        case .alreadyBlocked:
            return "This user is already blocked"
        case .userNotFound:
            return "User not found"
        }
    }
} 