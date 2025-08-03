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
    
    /// Validate usernames by checking if they exist in the database
    func validateMentions(_ usernames: [String]) async throws -> [Profile] {
        guard !usernames.isEmpty else { return [] }
        
        // Remove duplicates and empty strings
        let uniqueUsernames = Array(Set(usernames.filter { !$0.isEmpty }))
        
        // Search for profiles with case-insensitive matching
        let allProfiles: [Profile] = try await client.database
            .from("profiles")
            .select("id, username, display_name")
            .execute()
            .value
        
        // Find case-insensitive matches
        var matchingProfiles: [Profile] = []
        for profile in allProfiles {
            if let username = profile.username {
                for mentionUsername in uniqueUsernames {
                    if username.lowercased() == mentionUsername.lowercased() {
                        matchingProfiles.append(profile)
                        break
                    }
                }
            }
        }
        
        // Find exact matches (case-sensitive)
        var exactProfiles: [Profile] = []
        for profile in allProfiles {
            if let username = profile.username {
                for mentionUsername in uniqueUsernames {
                    if username == mentionUsername {
                        exactProfiles.append(profile)
                        break
                    }
                }
            }
        }
        
        // If we have exact matches, use those
        if !exactProfiles.isEmpty {
            return exactProfiles
        }
        
        // Otherwise, use case-insensitive matches but trim them to match the original case
        let notFoundUsernames = uniqueUsernames.filter { mentionUsername in
            !matchingProfiles.contains { profile in
                profile.username?.lowercased() == mentionUsername.lowercased()
            }
        }
        
        // For any usernames not found, try to find similar ones
        var similarUsernames: [String] = []
        for notFound in notFoundUsernames {
            let similar = allProfiles.compactMap { profile in
                profile.username
            }.filter { username in
                username.lowercased().contains(notFound.lowercased()) || notFound.lowercased().contains(username.lowercased())
            }
            similarUsernames.append(contentsOf: similar)
        }
        
        // Return the profiles we found
        return matchingProfiles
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
        } catch {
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