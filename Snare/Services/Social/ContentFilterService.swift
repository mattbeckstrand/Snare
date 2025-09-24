import Foundation

class ContentFilterService: ObservableObject {
    static let shared = ContentFilterService()
    
    private init() {}
    
    // MARK: - Content Filtering
    
    /// Checks if content contains inappropriate material
    /// - Parameters:
    ///   - text: The text to check
    ///   - maxLength: Optional maximum length. When nil, no length limit is enforced.
    /// - Returns: FilterResult with details about any violations
    func filterContent(_ text: String, maxLength: Int? = 1000) -> FilterResult {
        let lowercasedText = text.lowercased()
        
        // Check for empty or whitespace-only content
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return FilterResult(isAppropriate: false, reason: "Content cannot be empty")
        }
        
        // Check for excessive length (when a max is provided)
        if let maxLength = maxLength, text.count > maxLength {
            return FilterResult(isAppropriate: false, reason: "Content is too long (max \(maxLength) characters)")
        }
        
        // Allow profanity in reviews/comments. We still block hate speech, spam, and direct harassment.
        // IMPORTANT: Keep this list focused on severe content only.
        let inappropriateWords = [
            // Hate speech / self-harm encouragement
            "kill yourself", "kys",
            // Spam indicators
            "buy now", "click here", "free money", "make money fast",
            // Direct harassment phrases (keep specific; avoid catching normal criticism)
            "you're stupid", "you're dumb", "shut up", "nobody cares"
        ]
        
        for word in inappropriateWords {
            if lowercasedText.contains(word) {
                return FilterResult(isAppropriate: false, reason: "Content contains inappropriate language")
            }
        }
        
        // Check for excessive repetition (spam detection)
        let words = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        if words.count > 3 {
            let uniqueWords = Set(words)
            let repetitionRatio = Double(uniqueWords.count) / Double(words.count)
            if repetitionRatio < 0.3 {
                return FilterResult(isAppropriate: false, reason: "Content appears to be spam")
            }
        }
        
        // Check for excessive caps (shouting)
        let uppercaseCount = text.filter { $0.isUppercase }.count
        let totalLetters = text.filter { $0.isLetter }.count
        if totalLetters > 10 && Double(uppercaseCount) / Double(totalLetters) > 0.7 {
            return FilterResult(isAppropriate: false, reason: "Please avoid excessive capitalization")
        }
        
        return FilterResult(isAppropriate: true, reason: nil)
    }
    
    /// Sanitizes content by removing or replacing inappropriate content
    /// - Parameter text: The text to sanitize
    /// - Returns: Sanitized text
    func sanitizeContent(_ text: String) -> String {
        var sanitized = text
        
        // Replace common profanity with asterisks
        let profanityReplacements = [
            "fuck": "****",
            "shit": "****",
            "bitch": "*****",
            "asshole": "*******",
            "dick": "****",
            "pussy": "*****",
            "cock": "****"
        ]
        
        for (profanity, replacement) in profanityReplacements {
            sanitized = sanitized.replacingOccurrences(of: profanity, with: replacement, options: .caseInsensitive)
        }
        
        return sanitized
    }
    
    /// Checks if username is appropriate
    /// - Parameter username: The username to check
    /// - Returns: FilterResult with details about any violations
    func filterUsername(_ username: String) -> FilterResult {
        let lowercasedUsername = username.lowercased()
        
        // Check length
        if username.count < 3 {
            return FilterResult(isAppropriate: false, reason: "Username must be at least 3 characters")
        }
        
        if username.count > 20 {
            return FilterResult(isAppropriate: false, reason: "Username must be 20 characters or less")
        }
        
        // Check for inappropriate usernames
        let inappropriateUsernames = [
            "admin", "moderator", "support", "help", "official",
            "fuck", "shit", "bitch", "asshole", "dick", "pussy", "cock"
        ]
        
        for inappropriate in inappropriateUsernames {
            if lowercasedUsername.contains(inappropriate) {
                return FilterResult(isAppropriate: false, reason: "Username contains inappropriate content")
            }
        }
        
        // Check for valid characters (alphanumeric and underscores only)
        let validCharacterSet = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        let usernameCharacterSet = CharacterSet(charactersIn: username)
        
        if !usernameCharacterSet.isSubset(of: validCharacterSet) {
            return FilterResult(isAppropriate: false, reason: "Username can only contain letters, numbers, and underscores")
        }
        
        return FilterResult(isAppropriate: true, reason: nil)
    }
}

// MARK: - Supporting Types

struct FilterResult {
    let isAppropriate: Bool
    let reason: String?
    
    var errorMessage: String? {
        return isAppropriate ? nil : reason
    }
} 