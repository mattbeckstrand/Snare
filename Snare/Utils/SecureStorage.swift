import Foundation
import Security

/// Utility for securely storing sensitive data in the Keychain
class SecureStorage {
    static let shared = SecureStorage()
    
    private init() {}
    
    /// Save a string value to the Keychain
    /// - Parameters:
    ///   - value: The string value to save
    ///   - key: The key to associate with the value
    ///   - service: The service name (e.g., "me.Snare")
    /// - Returns: True if successful, false otherwise
    @discardableResult
    func saveString(_ value: String, forKey key: String, service: String) -> Bool {
        // Convert string to data
        guard let data = value.data(using: .utf8) else {
            return false
        }
        
        // Create query dictionary
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        
        // Delete any existing item
        SecItemDelete(query as CFDictionary)
        
        // Add the new item
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    /// Retrieve a string value from the Keychain
    /// - Parameters:
    ///   - key: The key associated with the value
    ///   - service: The service name (e.g., "me.Snare")
    /// - Returns: The string value if found, nil otherwise
    func getString(forKey key: String, service: String) -> String? {
        // Create query dictionary
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        // Query the Keychain
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        // Check if successful
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        
        // Convert data to string
        return String(data: data, encoding: .utf8)
    }
    
    /// Delete a value from the Keychain
    /// - Parameters:
    ///   - key: The key associated with the value
    ///   - service: The service name (e.g., "me.Snare")
    /// - Returns: True if successful, false otherwise
    @discardableResult
    func deleteString(forKey key: String, service: String) -> Bool {
        // Create query dictionary
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        
        // Delete the item
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
    
    /// Save tokens for a music platform
    /// - Parameters:
    ///   - tokens: The tokens to save
    ///   - service: The service name (e.g., "spotify", "apple_music")
    /// - Returns: True if successful, false otherwise
    @discardableResult
    func saveTokens(tokens: SpotifyTokens, service: String) -> Bool {
        let service = "me.Snare.\(service)"
        
        let accessTokenSuccess = saveString(tokens.accessToken, forKey: "accessToken", service: service)
        let refreshTokenSuccess = saveString(tokens.refreshToken, forKey: "refreshToken", service: service)
        
        return accessTokenSuccess && refreshTokenSuccess
    }
    
    /// Get tokens for a music platform
    /// - Parameter service: The service name (e.g., "spotify", "apple_music")
    /// - Returns: The tokens if found, nil otherwise
    func getTokens(service: String) -> SpotifyTokens? {
        let service = "me.Snare.\(service)"
        
        guard let accessToken = getString(forKey: "accessToken", service: service),
              let refreshToken = getString(forKey: "refreshToken", service: service) else {
            return nil
        }
        
        return SpotifyTokens(accessToken: accessToken, refreshToken: refreshToken)
    }
    
    /// Delete tokens for a music platform
    /// - Parameter service: The service name (e.g., "spotify", "apple_music")
    /// - Returns: True if successful, false otherwise
    @discardableResult
    func deleteTokens(service: String) -> Bool {
        let service = "me.Snare.\(service)"
        
        let accessTokenSuccess = deleteString(forKey: "accessToken", service: service)
        let refreshTokenSuccess = deleteString(forKey: "refreshToken", service: service)
        
        return accessTokenSuccess && refreshTokenSuccess
    }
} 