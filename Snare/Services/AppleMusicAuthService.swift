import Foundation
import MusicKit
import SwiftUI

enum AppleMusicAuthStatus {
    case notDetermined
    case authorizing
    case authorized
    case notAuthorized
}

@MainActor
class AppleMusicAuthService {
    static let shared = AppleMusicAuthService()
    private let secureStorage = SecureStorage.shared
    
    private init() {}
    
    /// Request authorization for Apple Music
    /// - Returns: The authorization status
    func requestAuthorization() async throws {
        let status = await MusicAuthorization.request()
        guard status == .authorized else {
            throw AppleMusicError.notAuthorized
        }
    }
    
    /// Check if the user is authorized for Apple Music
    /// - Returns: Boolean indicating if the user is authorized
    func isAuthorized() async -> Bool {
        await MusicAuthorization.currentStatus == .authorized
    }
    
    /// Get the current authorization status
    /// - Returns: The current authorization status
    func getCurrentAuthStatus() async -> AppleMusicAuthStatus {
        let status = await MusicAuthorization.currentStatus
        switch status {
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .notAuthorized
        case .restricted:
            return .notAuthorized
        case .authorized:
            return .authorized
        @unknown default:
            return .notDetermined
        }
    }
    
    /// Revoke Apple Music authorization
    /// Note: This doesn't actually revoke access - users must do this in Settings
    /// This method just cleans up local state
    func revokeAuthorization() {
        // No direct way to revoke MusicKit authorization
        // User must go to Settings > Privacy > Media & Apple Music
        print("To revoke Apple Music authorization, go to Settings > Privacy > Media & Apple Music")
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
    private func requestDeveloperToken() {
        // No implementation needed for iOS MusicKit integration
    }
} 