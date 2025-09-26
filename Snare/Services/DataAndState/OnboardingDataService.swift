import Foundation

/// Service for applying pre-authentication onboarding data to user profiles
@MainActor
class OnboardingDataService {
    static let shared = OnboardingDataService()
    
    private let profileService = ProfileService.shared
    private let supabaseService = SupabaseService.shared
    
    private init() {}
    
    /// Apply collected pre-auth data to the user's profile after authentication
    func applyPreAuthDataToProfile(_ data: [String: Any]) async throws {
        guard !data.isEmpty else {
            print("[OnboardingDataService] No pre-auth data to apply")
            return
        }
        
        print("[OnboardingDataService] Applying pre-auth data: \(data)")
        
        // Prepare profile updates
        var profileUpdates: [String: Any] = [:]
        
        // Apply favorite artist
        if let favoriteArtist = data["favorite_artist"] as? String {
            profileUpdates["favorite_artist"] = favoriteArtist
        }
        
        // Apply disliked genres
        if let dislikedGenres = data["disliked_genres"] as? [String] {
            profileUpdates["disliked_genres"] = dislikedGenres
        }
        
        // Apply underrated artists
        if let underratedArtists = data["underrated_artists"] as? [String] {
            profileUpdates["underrated_artists"] = underratedArtists
        }
        
        // Apply reviewing style
        if let reviewingStyle = data["reviewing_style"] as? String {
            profileUpdates["reviewing_style"] = reviewingStyle
        }
        
        // Apply any additional notes
        if let notes = data["onboarding_notes"] as? [String] {
            profileUpdates["onboarding_notes"] = notes
        }
        
        // Add metadata about onboarding completion
        profileUpdates["pre_auth_onboarding_completed"] = true
        profileUpdates["pre_auth_onboarding_completed_at"] = ISO8601DateFormatter().string(from: Date())
        
        // Update the profile
        try await updateProfileWithData(profileUpdates)
        
        // Clear the stored pre-auth data since it's been applied
        clearStoredPreAuthData()
        
        print("[OnboardingDataService] Successfully applied pre-auth data to profile")
    }
    
    /// Load any stored pre-auth data that hasn't been applied yet
    func getStoredPreAuthData() -> [String: Any]? {
        guard let data = UserDefaults.standard.data(forKey: "collectedOnboardingData"),
              let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        
        return jsonObject
    }
    
    /// Store pre-auth data for later application
    func storePreAuthData(_ data: [String: Any]) {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: data) else {
            print("[OnboardingDataService] Failed to serialize pre-auth data")
            return
        }
        
        UserDefaults.standard.set(jsonData, forKey: "collectedOnboardingData")
        print("[OnboardingDataService] Stored pre-auth data for later application")
    }
    
    /// Clear stored pre-auth data
    func clearStoredPreAuthData() {
        UserDefaults.standard.removeObject(forKey: "collectedOnboardingData")
        print("[OnboardingDataService] Cleared stored pre-auth data")
    }
    
    /// Check if there's pending pre-auth data to apply
    func hasPendingPreAuthData() -> Bool {
        return getStoredPreAuthData() != nil
    }
    
    /// Apply any pending pre-auth data after successful authentication
    func applyPendingDataIfNeeded() async throws {
        if let storedData = getStoredPreAuthData() {
            try await applyPreAuthDataToProfile(storedData)
        }
    }
    
    private func updateProfileWithData(_ updates: [String: Any]) async throws {
        // Use the existing profile service to update the user's profile
        // This assumes we have a method to update custom profile fields
        
        // For now, we'll use the Supabase service directly to update the profiles table
        // TODO: This should be integrated with the existing ProfileService methods
        
        guard let userId = AuthService.shared.session?.user.id else {
            throw OnboardingDataError.noAuthenticatedUser
        }
        
        do {
            // Convert [String: Any] to [String: Encodable] for Supabase compatibility
            var encodableUpdates: [String: SupabaseService.AnyEncodable] = [:]
            for (key, value) in updates {
                encodableUpdates[key] = SupabaseService.AnyEncodable(value)
            }
            
            // Update the user's profile with the collected data
            try await supabaseService.client
                .from("profiles")
                .update(encodableUpdates)
                .eq("id", value: userId.uuidString)
                .execute()
            
            print("[OnboardingDataService] Successfully updated profile in database")
            
        } catch {
            print("[OnboardingDataService] Failed to update profile: \(error)")
            throw OnboardingDataError.profileUpdateFailed(error)
        }
    }
}

enum OnboardingDataError: LocalizedError {
    case noAuthenticatedUser
    case profileUpdateFailed(Error)
    case dataSerializationFailed
    
    var errorDescription: String? {
        switch self {
        case .noAuthenticatedUser:
            return "No authenticated user found"
        case .profileUpdateFailed(let error):
            return "Failed to update profile: \(error.localizedDescription)"
        case .dataSerializationFailed:
            return "Failed to serialize onboarding data"
        }
    }
}

/// Extension to enhance the PreAuthOnboardingView with better data handling
extension PreAuthOnboardingState {
    /// Store collected data for later application after authentication
    func storeCollectedDataForLaterApplication() {
        let data = userProfile.toProfileData()
        OnboardingDataService.shared.storePreAuthData(data)
    }
}
