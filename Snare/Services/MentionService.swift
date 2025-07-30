import Foundation
import Supabase

@MainActor
class MentionService: ObservableObject {
    static let shared = MentionService()
    
    private let client: SupabaseClient
    
    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }
    
    // MARK: - Mention Parsing
    
    /// Extract @mentions from text using regex
    func extractMentions(from text: String) -> [String] {
        let pattern = #"@([a-zA-Z0-9_]{3,20})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        
        return matches.compactMap { match in
            if let range = Range(match.range(at: 1), in: text) {
                return String(text[range])
            }
            return nil
        }
    }
    
    /// Find the current @mention being typed at cursor position
    func findCurrentMention(in text: String, cursorPosition: String.Index) -> (range: Range<String.Index>, username: String)? {
        // Find the most recent @ symbol before cursor
        let beforeCursor = text[..<cursorPosition]
        guard let atIndex = beforeCursor.lastIndex(of: "@") else { return nil }
        
        // Check if there's a space between @ and cursor (which would end the mention)
        let afterAt = text[atIndex...]
        if afterAt.contains(" ") && afterAt.firstIndex(of: " ")! < cursorPosition {
            return nil
        }
        
        // Extract the username part
        let startIndex = text.index(after: atIndex)
        let username = String(text[startIndex..<cursorPosition])
        
        // Validate username format (only letters, numbers, underscores)
        let allowedCharacterSet = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
        guard username.unicodeScalars.allSatisfy({ allowedCharacterSet.contains($0) }) else { return nil }
        
        return (range: atIndex..<cursorPosition, username: username)
    }
    
    // MARK: - User Validation
    
    /// Validate that usernames exist and return valid profiles
    func validateMentions(_ usernames: [String]) async throws -> [Profile] {
        guard !usernames.isEmpty else { return [] }
        
        print("🔍 [MENTION VALIDATION DEBUG] Starting mention validation for usernames: \(usernames)")
        
        let uniqueUsernames = Array(Set(usernames))
        print("🔍 [MENTION VALIDATION DEBUG] Unique usernames to search: \(uniqueUsernames)")
        
        // First, let's see ALL profiles that might match (case-insensitive search)
        print("🔍 [MENTION VALIDATION DEBUG] Searching for profiles with case-insensitive matching...")
        let allProfiles: [Profile] = try await client
            .from("profiles")
            .select()
            .execute()
            .value
        
        print("🔍 [MENTION VALIDATION DEBUG] Total profiles in database: \(allProfiles.count)")
        
        // Find profiles that match case-insensitively (with whitespace trimming)
        let matchingProfiles = allProfiles.filter { profile in
            guard let username = profile.username else { return false }
            let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
            return uniqueUsernames.contains { searchUsername in
                trimmedUsername.lowercased() == searchUsername.lowercased()
            }
        }
        
        print("🔍 [MENTION VALIDATION DEBUG] Case-insensitive matches found: \(matchingProfiles.count)")
        for profile in matchingProfiles {
            print("🔍 [MENTION VALIDATION DEBUG]   - Found: '\(profile.username ?? "nil")' (id: \(profile.id))")
        }
        
        // Also try the original exact search
        let exactProfiles: [Profile] = try await client
            .from("profiles")
            .select()
            .in("username", values: uniqueUsernames)
            .execute()
            .value
            
        print("🔍 [MENTION VALIDATION DEBUG] Exact matches found: \(exactProfiles.count)")
        for profile in exactProfiles {
            print("🔍 [MENTION VALIDATION DEBUG]   - Exact: '\(profile.username ?? "nil")' (id: \(profile.id))")
        }
        
        let foundUsernames = exactProfiles.compactMap { $0.username }
        let notFoundUsernames = uniqueUsernames.filter { !foundUsernames.contains($0) }
        
        if !notFoundUsernames.isEmpty {
            print("🔍 [MENTION VALIDATION DEBUG] Usernames not found with exact search: \(notFoundUsernames)")
            
            // Show some similar usernames for debugging
            let similarUsernames = allProfiles.compactMap { $0.username }.filter { dbUsername in
                notFoundUsernames.contains { searchUsername in
                    dbUsername.lowercased().contains(searchUsername.lowercased()) || 
                    searchUsername.lowercased().contains(dbUsername.lowercased())
                }
            }
            if !similarUsernames.isEmpty {
                print("🔍 [MENTION VALIDATION DEBUG] Similar usernames in database: \(similarUsernames)")
            }
        }
        
        // Use the trimmed matches if exact matches failed but trimmed matches exist
        let finalProfiles = exactProfiles.isEmpty ? matchingProfiles : exactProfiles
        print("🔍 [MENTION VALIDATION DEBUG] Returning \(finalProfiles.count) validated profiles (using \(exactProfiles.isEmpty ? "trimmed" : "exact") matches)")
        return finalProfiles
    }
    
    /// Search for users by username (for autocomplete)
    func searchUsers(query: String, limit: Int = 10) async throws -> [Profile] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        guard query.count >= 1 else { return [] } // Allow single character search
        
        // Search both username and display_name for better results
        let profiles: [Profile] = try await client
            .from("profiles")
            .select()
            .or("username.ilike.%\(query)%,display_name.ilike.%\(query)%")
            .or("privacy_settings->>show_in_discovery.eq.true,privacy_settings->>show_in_discovery.is.null")
            .limit(limit)
            .order("username", ascending: true)
            .execute()
            .value
        
        // Sort results: exact username matches first, then starts-with, then contains
        return profiles.sorted { profile1, profile2 in
            let username1 = profile1.username?.lowercased() ?? ""
            let username2 = profile2.username?.lowercased() ?? ""
            let queryLower = query.lowercased()
            
            // Exact match first
            if username1 == queryLower && username2 != queryLower { return true }
            if username2 == queryLower && username1 != queryLower { return false }
            
            // Starts with query second
            if username1.hasPrefix(queryLower) && !username2.hasPrefix(queryLower) { return true }
            if username2.hasPrefix(queryLower) && !username1.hasPrefix(queryLower) { return false }
            
            // Alphabetical for the rest
            return username1 < username2
        }
    }
    
    // MARK: - Mention Storage
    
    /// Save mentions to database
    func saveMentions(
        mentionedUsers: [Profile],
        mentioningUserId: UUID,
        contentType: Mention.ContentType,
        contentId: UUID
    ) async throws {
        guard !mentionedUsers.isEmpty else { return }
        
        print("Saving mentions for contentId: \(contentId)")
        
        let mentions = mentionedUsers.map { profile in
            MentionInsert(
                mentioned_user_id: profile.id,
                mentioning_user_id: mentioningUserId.uuidString,
                content_type: contentType.rawValue,
                content_id: contentId.uuidString
            )
        }
        
        do {
            try await client
                .from("mentions")
                .insert(mentions)
                .execute()
            print("Successfully saved \(mentions.count) mentions.")
        } catch {
            print("Failed to save mentions: \(error.localizedDescription)")
            throw error
        }
    }
    
    /// Get mentions for specific content
    func getMentions(for contentType: Mention.ContentType, contentId: UUID) async throws -> [Mention] {
        return try await client
            .from("mentions")
            .select()
            .eq("content_type", value: contentType.rawValue)
            .eq("content_id", value: contentId.uuidString)
            .execute()
            .value
    }
    
    /// Delete mentions for specific content (used when content is deleted)
    func deleteMentions(for contentType: Mention.ContentType, contentId: UUID) async throws {
        try await client
            .from("mentions")
            .delete()
            .eq("content_type", value: contentType.rawValue)
            .eq("content_id", value: contentId.uuidString)
            .execute()
    }
    
    // MARK: - Text Processing
    
    /// Replace @mentions in text with formatted versions (for display)
    func processText(_ text: String, mentionedUsers: [Profile]) -> String {
        var processedText = text
        let usernameLookup = Dictionary(uniqueKeysWithValues: mentionedUsers.map { ($0.username ?? "", $0) })
        
        let pattern = #"@([a-zA-Z0-9_]{3,20})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        
        // Process matches in reverse order to maintain string indices
        for match in matches.reversed() {
            if let range = Range(match.range, in: text),
               let usernameRange = Range(match.range(at: 1), in: text) {
                let username = String(text[usernameRange])
                
                if usernameLookup[username] != nil {
                    // Keep the @mention as is for now - UI components will handle styling
                    continue
                } else {
                    // Remove @ for invalid mentions
                    processedText.replaceSubrange(range, with: username)
                }
            }
        }
        
        return processedText
    }
}