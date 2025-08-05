import Foundation

enum UsernameValidationError: LocalizedError {
    case tooShort
    case tooLong
    case invalidCharacters
    case startsWithUnderscore
    case endsWithUnderscore
    case consecutiveUnderscores
    case containsPeriods
    case containsSpaces
    case reservedWord
    case isEmpty
    
    var errorDescription: String? {
        switch self {
        case .tooShort:
            return "Username must be at least 3 characters long"
        case .tooLong:
            return "Username must be 20 characters or less"
        case .invalidCharacters:
            return "Username can only contain letters, numbers, and underscores"
        case .startsWithUnderscore:
            return "Username cannot start with an underscore"
        case .endsWithUnderscore:
            return "Username cannot end with an underscore"
        case .consecutiveUnderscores:
            return "Username cannot contain consecutive underscores"
        case .containsPeriods:
            return "Username cannot contain periods"
        case .containsSpaces:
            return "Username cannot contain spaces"
        case .reservedWord:
            return "This username is not allowed"
        case .isEmpty:
            return "Username is required"
        }
    }
}

struct UsernameValidator {
    private static let reservedWords = [
        "admin", "administrator", "root", "support", "help", "api", "www", "mail", "email",
        "commit", "diff", "fixme", "username", "user_", "snare", "app", "system", "null",
        "undefined", "test", "demo", "guest", "anonymous", "moderator", "mod", "staff"
    ]
    
    static func validate(_ username: String) -> Result<String, UsernameValidationError> {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Check if empty
        guard !trimmed.isEmpty else {
            return .failure(.isEmpty)
        }
        
        // Check length
        guard trimmed.count >= 3 else {
            return .failure(.tooShort)
        }
        
        guard trimmed.count <= 20 else {
            return .failure(.tooLong)
        }
        
        // Check for spaces
        if trimmed.contains(" ") {
            return .failure(.containsSpaces)
        }
        
        // Check for periods
        if trimmed.contains(".") {
            return .failure(.containsPeriods)
        }
        
        // Check for invalid characters (only allow letters, numbers, underscores)
        let allowedCharacterSet = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
        if trimmed.unicodeScalars.contains(where: { !allowedCharacterSet.contains($0) }) {
            return .failure(.invalidCharacters)
        }
        
        // Check underscore rules
        if trimmed.hasPrefix("_") {
            return .failure(.startsWithUnderscore)
        }
        
        if trimmed.hasSuffix("_") {
            return .failure(.endsWithUnderscore)
        }
        
        if trimmed.contains("__") {
            return .failure(.consecutiveUnderscores)
        }
        
        // Check for reserved words
        let lowercased = trimmed.lowercased()
        if reservedWords.contains(where: { lowercased.contains($0) }) {
            return .failure(.reservedWord)
        }
        
        return .success(trimmed)
    }
    
    static func isValid(_ username: String) -> Bool {
        switch validate(username) {
        case .success(let validatedUsername):
            // Additional content filtering check
            let filterResult = ContentFilterService.shared.filterContent(validatedUsername)
            return filterResult.isAppropriate
        case .failure:
            return false
        }
    }
    
    static func getValidationError(_ username: String) -> String? {
        switch validate(username) {
        case .success:
            return nil
        case .failure(let error):
            return error.localizedDescription
        }
    }
}