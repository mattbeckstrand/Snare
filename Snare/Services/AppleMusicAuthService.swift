import Foundation
import MusicKit
import SwiftUI

@MainActor
final class AppleMusicAuthService {
    static let shared = AppleMusicAuthService()
    private let secureStorage = SecureStorage.shared
    
    private init() {}
    
    /// Request authorization for Apple Music
    /// - Returns: The authorization status
    func requestAuthorization() async throws -> MusicAuthorization.Status {
        let status = await MusicAuthorization.request()
        
        if status == .authorized {
            try await requestDeveloperToken()
        }
        
        return status
    }
    
    /// Check if the user is authorized for Apple Music
    /// - Returns: Boolean indicating if the user is authorized
    func isAuthorized() async -> Bool {
        let status = await MusicAuthorization.currentStatus
        return status == .authorized
    }
    
    /// Get the current authorization status
    /// - Returns: The current MusicAuthorization.Status
    func getCurrentStatus() async -> MusicAuthorization.Status {
        return await MusicAuthorization.currentStatus
    }
    
    /// Revoke Apple Music authorization
    /// Note: This doesn't actually revoke access - users must do this in Settings
    /// This method just cleans up local state
    func revokeAuthorization() {
        // Clean up any local state if needed
        // Apple Music authorization can only be revoked by the user in Settings
        deleteDeveloperToken()
    }
    
    /// Save the developer token for Apple Music API access
    /// - Parameter token: The developer token to save
    func saveDeveloperToken(_ token: String) {
        _ = secureStorage.saveString(token, forKey: "appleMusicDeveloperToken", service: "me.Snare.apple_music")
    }
    
    /// Get the saved developer token
    /// - Returns: The saved developer token, if any
    func getDeveloperToken() -> String? {
        return secureStorage.getString(forKey: "appleMusicDeveloperToken", service: "me.Snare.apple_music")
    }
    
    /// Delete the saved developer token
    func deleteDeveloperToken() {
        _ = secureStorage.deleteString(forKey: "appleMusicDeveloperToken", service: "me.Snare.apple_music")
    }
    
    /// Generate a new developer token using the app's configuration
    /// - Returns: A new developer token
    func generateDeveloperToken() -> String {
        fatalError("Developer token generation is not required for iOS MusicKit integration. MusicKit handles authentication automatically.")
    }
    
    /// Request a developer token for Apple Music API
    private func requestDeveloperToken() async throws {
        // No implementation needed for iOS MusicKit integration
    }
} 