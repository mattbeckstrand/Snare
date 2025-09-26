import Foundation
import Combine
import Supabase
import SwiftUI

@MainActor
class AuthService {
    static let shared = AuthService()

    private let client: SupabaseClient?
    var session: Session?
    
    // Add error state
    @Published var initializationError: String?

    var authStateChanges: AsyncStream<(event: AuthChangeEvent, session: Session?)> {
        guard let client = client else {
            return AsyncStream { continuation in
                continuation.finish()
            }
        }
        return client.auth.authStateChanges
    }

    private init() {
        guard AppConfig.shared.isConfigurationValid else {
            self.client = nil
            self.initializationError = AppConfig.shared.configurationError
            return
        }

        // Reuse global client
        self.client = SupabaseService.shared.client
        self.initializationError = nil
        
        // Try to restore existing session
        Task {
            await restoreSession()
        }

        // Keep Realtime bound to the current session
        Task { @MainActor in
            for await change in SupabaseService.shared.client.auth.authStateChanges {
                switch change.event {
                case .initialSession, .signedIn, .tokenRefreshed:
                    SupabaseService.shared.configureRealtimeAuthForCurrentSession()
                case .signedOut, .userDeleted:
                    SupabaseService.shared.configureRealtimeAuthForCurrentSession()
                default:
                    break
                }
            }
        }
    }

    // MARK: - Authentication

    func getCurrentSession() -> Session? {
        return session
    }

    func signIn(email: String, password: String) async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        do {
            let session = try await SupabaseService.shared.client.auth.signIn(email: email, password: password)
            await MainActor.run {
                self.session = session
                print("[AuthService] signIn success user=\(session.user.id.uuidString.prefix(8)) token=\(session.accessToken.prefix(8))…")
            }
            
            // Register device token after sign in
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            
            return session
        } catch {
            throw error
        }
    }

    func signUp(email: String, password: String, username: String) async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        do {
            let response = try await SupabaseService.shared.client.auth.signUp(
                email: email,
                password: password,
                data: ["username": AnyJSON.string(username)]
            )
            
            guard let session = response.session else {
                throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "User registration successful, but session is missing. Email confirmation might be required."])
            }
            
            await MainActor.run {
                self.session = session
                print("[AuthService] signUp success user=\(session.user.id.uuidString.prefix(8)) token=\(session.accessToken.prefix(8))…")
            }
            
            // Register device token after sign up
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            
            return session
        } catch {
            throw error
        }
    }

    /// Resend confirmation email for a pending signup
    func resendConfirmationEmail(to email: String) async throws {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        // Prefer native resend API if available; otherwise fallback to re-invoking signUp (idempotent in Supabase)
        if let resend = client.auth as? AnyObject, resend.responds(to: Selector(("resend:type:email:phone:redirectTo:"))) {
            // Unknown at compile-time; safe fallback below
        }
        
        // Fallback strategy: call the x-platform resend endpoint via generic invoke if Swift SDK lacks resend
        // Attempt using signUp again which triggers another confirmation email for unconfirmed users
        _ = try await client.auth.signUp(
            email: email,
            password: UUID().uuidString, // dummy password ignored for existing unconfirmed user
            data: nil
        )
        
        // Note: The redirect target should be configured in Supabase dashboard to snare://email-confirm
    }

    func signOut() async throws {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        // Capture user id before clearing session
        let signedOutUserId = self.session?.user.id.uuidString
        try await client.auth.signOut()
        print("[AuthService] signOut")
        self.session = nil
        
        // Clear all user-specific caches on logout
        HomeViewCacheManager.shared.invalidateAllCaches()
        CacheService.shared.remove(byPrefix: "homeview_")
        // Remove per-user caches for the user who just signed out, if known
        if let signedOutUserId = signedOutUserId {
            CacheService.shared.removeAll(containing: ":\(signedOutUserId)")
        }
        CacheService.shared.cleanupLegacyKeys()
        CacheService.shared.clearMemory()
        // Also clear image caches so avatars/artwork refresh after app reset
        ImageReloadManager.shared.bump()
        
        // Reset local music provider state
        MusicPlatformAuthViewModel.shared.disconnectSpotify()
        MusicPlatformAuthViewModel.shared.disconnectAppleMusic()
    }

    func updatePassword(newPassword: String) async throws {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        try await client.auth.update(user: UserAttributes(password: newPassword))
    }
    
    func resetPassword(email: String) async throws {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        try await client.auth.resetPasswordForEmail(
            email,
            redirectTo: URL(string: "snare://password-reset")!
        )
    }
    
    func setSessionWithTokens(accessToken: String, refreshToken: String) async throws {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        try await client.auth.setSession(accessToken: accessToken, refreshToken: refreshToken)
    }
    
    func exchangeCodeForSession(code: String) async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        return try await client.auth.exchangeCodeForSession(authCode: code)
    }

    func restoreSession() async {
        guard let client = client else { return }
        
        // Try up to 3 times with exponential backoff
        var attempts = 0
        let maxAttempts = 3
        
        while attempts < maxAttempts {
            do {
                let session = try await client.auth.session
                await MainActor.run {
                    self.session = session
                    // Now that we have a session, refresh platform authorizations so UI reflects connections
                    MusicPlatformAuthViewModel.shared.refreshAuthorizations()
                }
                return // Success!
                
            } catch {
                attempts += 1
                
                if attempts < maxAttempts {
                    // Wait before retry: 1s, 2s, 4s
                    let delay = UInt64(1_000_000_000 * Int(pow(2.0, Double(attempts - 1))))
                    try? await Task.sleep(nanoseconds: delay)
                } else {
                    // All retries failed - notify instead of silent logout
                    await MainActor.run {
                        self.session = nil
                        NotificationCenter.default.post(
                            name: .sessionRestorationFailed, 
                            object: error.localizedDescription
                        )
                    }
                }
            }
        }
    }

    func refreshSession() async throws -> Session {
        do {
            let session = try await SupabaseService.shared.client.auth.refreshSession()
            await MainActor.run {
                self.session = session
                print("[AuthService] refreshSession token=\(session.accessToken.prefix(8))…")
            }
            
            // Register device token after session refresh
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            
            return session
        } catch {
            throw error
        }
    }
    
    /// Sign in with Apple using native AuthenticationServices (deprecated OAuth version)
    @available(*, deprecated, message: "Use signInWithAppleNative() for native authentication flow")
    func signInWithApple() async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        do {
            let session = try await client.auth.signInWithOAuth(
                provider: .apple,
                redirectTo: URL(string: "snare://apple-callback")!
            )
            
            // Register device token after sign in with Apple
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            
            return session
        } catch {
            throw error
        }
    }
    
    /// Sign in with Apple using native AuthenticationServices framework
    /// This method provides Face ID / Touch ID authentication and returns a Supabase session
    func signInWithAppleNative() async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        print("[AuthService] Starting native Apple Sign In flow")
        
        do {
            // Use the native Apple Sign In service to get credentials
            let appleCredential = try await AppleSignInService.shared.triggerAppleLogin()
            print("[AuthService] Got Apple credential for user: \(appleCredential.userID.prefix(8))...")
            
            // Use Supabase's Apple provider with the identity token
            // This verifies the Apple JWT and creates/signs in the user
            let session = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(
                    provider: .apple,
                    idToken: appleCredential.identityToken
                )
            )
            
            await MainActor.run {
                self.session = session
                print("[AuthService] Native Apple Sign In success user=\(session.user.id.uuidString.prefix(8)) token=\(session.accessToken.prefix(8))…")
            }
            
            // If this is a first-time sign-in and we have user info, update the profile
            if let email = appleCredential.email, let displayName = appleCredential.displayName {
                print("[AuthService] First-time Apple Sign In detected, updating profile with email: \(email), name: \(displayName)")
                await updateProfileWithAppleInfo(email: email, displayName: displayName)
            }
            
            // Register device token after sign in
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            
            return session
            
        } catch {
            print("[AuthService] Native Apple Sign In failed: \(error)")
            throw error
        }
    }
    
    /// Update user profile with Apple Sign In information (email and display name)
    private func updateProfileWithAppleInfo(email: String, displayName: String) async {
        guard let client = client, let userId = session?.user.id else {
            print("[AuthService] Cannot update profile - no client or session")
            return
        }
        
        do {
            // Update the profile in Supabase with Apple-provided information
            struct AppleProfileUpdate: Encodable {
                let email: String?
                let display_name: String?
            }
            
            let updateData = AppleProfileUpdate(
                email: email,
                display_name: displayName
            )
            
            try await client
                .from("profiles")
                .update(updateData)
                .eq("id", value: userId.uuidString)
                .execute()
                
            print("[AuthService] Successfully updated profile with Apple info")
            
        } catch {
            // Don't fail the auth flow if profile update fails
            print("[AuthService] Failed to update profile with Apple info: \(error)")
        }
    }
    
    // MARK: - Account Deletion

    /// Permanently delete the currently authenticated account.
    /// This expects an Edge Function named "delete-account" to handle the server-side deletion of the auth user
    /// as well as any related profile data. The function must require an authenticated JWT (no service role key).
    /// After a successful invocation, the local session is cleared via `signOut()`.
    @discardableResult
    func deleteAccount() async throws -> Bool {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        guard session != nil else {
            throw NSError(domain: "AuthService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        // Invoke Edge Function (expects 200 success on proper deletion)
        try await client.functions.invoke("delete-account")
        try await signOut()
        return true
    }
    
    // MARK: - Profile Updates
    
    /// Sets the user's preferred music platform for opening external links.
    /// This is a "fire-and-forget" operation that runs in the background.
    func setPrimaryMusicPlatform(_ platform: String) async {
        guard let client = client, let userId = self.session?.user.id else {
            return
        }
        
        do {
            try await client
                .from("profiles")
                .update(["primary_music_platform": platform])
                .eq("id", value: userId)
                .execute()
        } catch {
            // Silently log the error, as this is not a critical path.

        }
    }
    
    /// Clears all platform connections for users who choose no music platform.
    /// This is a "fire-and-forget" operation that runs in the background.
    func clearAllPlatformConnections() async {
        guard let client = client, let userId = self.session?.user.id else {
            return
        }
        
        do {
            // Deactivate all platform connections for this user
            let result = try await client
                .from("platform_connections")
                .update(["is_active": false])
                .eq("user_id", value: userId.uuidString)
                .execute()
            
            // Also clear the primary music platform preference
            // Use a proper struct to handle nil values
            struct ProfileUpdate: Encodable {
                let primary_music_platform: String?
            }
            
            let updateData = ProfileUpdate(primary_music_platform: nil)
            
            let profileResult = try await client
                .from("profiles")
                .update(updateData)
                .eq("id", value: userId.uuidString)
                .execute()
            
        } catch {
            // Log the error more prominently since this is critical for the "Other" onboarding path
        }
    }
}
