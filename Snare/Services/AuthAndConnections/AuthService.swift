import Foundation
import Combine
import Supabase
import SwiftUI
import GoogleSignIn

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
    
    /// Sign in with Apple (OAuth flow through Supabase)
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
    
    /// Google Sign In (OAuth flow through Supabase)
    func signInWithGoogle() async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        do {
            let credential = try await GoogleSignInService.shared.triggerGoogleLogin()
            
            guard let idToken = credential.idToken else {
                throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No ID token received from Google"])
            }
            
            // DEBUG: Inspect ID token payload for nonce presence
            if let nonceInToken = Self.extractNonce(fromIDToken: idToken) {
                print("[AuthService] Google ID token contains nonce: \(nonceInToken.prefix(8))…")
            } else {
                print("[AuthService] Google ID token has no nonce claim")
            }

            // Use Supabase's signInWithIdToken for Google ID tokens
            // This verifies the token with Google and creates/retrieves the user
            let session = try await client.auth.signInWithIdToken(
                credentials: .init(
                    provider: .google,
                    idToken: idToken,
                    accessToken: credential.accessToken
                )
            )
            
            await MainActor.run {
                self.session = session
                print("[AuthService] Google Sign In success user=\(session.user.id.uuidString.prefix(8)) token=\(session.accessToken.prefix(8))…")
            }
            
            // If this is the first sign-in and we have user details, store them
            if let email = credential.email,
               let fullName = credential.fullName {
                await updateUserProfileWithGoogleData(email: email, fullName: fullName, profileImageURL: credential.profileImageURLString)
            }
            
            // Register device token after sign in
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            
            return session
            
        } catch {
            print("[AuthService] Failed to process Google credential: \(error)")
            throw error
        }
    }

    // MARK: - Helpers (JWT decoding for debug)
    private static func extractNonce(fromIDToken idToken: String) -> String? {
        let segments = idToken.split(separator: ".")
        guard segments.count >= 2 else { return nil }
        let payloadSegment = String(segments[1])
        guard let payloadData = base64URLDecode(payloadSegment) else { return nil }
        if let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] {
            if let nonce = json["nonce"] as? String { return nonce }
            if let nonce = json["nonce_supported"] as? String { return nonce }
        }
        return nil
    }

    private static func base64URLDecode(_ base64URL: String) -> Data? {
        var base64 = base64URL
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padding = 4 - (base64.count % 4)
        if padding < 4 { base64.append(String(repeating: "=", count: padding)) }
        return Data(base64Encoded: base64)
    }
    
    /// Native Sign in with Apple using ASAuthorizationController
    /// This provides the native Face ID / Touch ID experience
    func signInWithAppleNative() async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        print("[AuthService] Starting native Apple Sign In flow")
        
        // Use the native Apple Sign In service
        let credential = try await AppleSignInService.shared.triggerAppleLogin()
        
        print("[AuthService] Received Apple credential for user: \(credential.userID.prefix(8))...")
        
        // Convert the native credential to a Supabase session
        return try await processAppleCredential(credential)
    }
    
    private func processAppleCredential(_ credential: AppleSignInCredential) async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        guard let identityToken = credential.identityTokenString else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No identity token received from Apple"])
        }
        
        do {
            // Use Supabase's signInWithIdToken for Apple ID tokens
            // This verifies the token with Apple and creates/retrieves the user
            let session = try await client.auth.signInWithIdToken(
                credentials: .init(
                    provider: .apple,
                    idToken: identityToken
                )
            )
            
            await MainActor.run {
                self.session = session
                print("[AuthService] Native Apple Sign In success user=\(session.user.id.uuidString.prefix(8)) token=\(session.accessToken.prefix(8))…")
            }
            
            // If this is the first sign-in and we have user details, store them
            if let email = credential.email,
               let fullName = credential.formattedFullName {
                await updateUserProfileWithAppleData(email: email, fullName: fullName)
            }
            
            // Register device token after sign in
            await PushNotificationService.shared.registerDeviceTokenIfNeeded()
            
            return session
            
        } catch {
            print("[AuthService] Failed to process Apple credential: \(error)")
            throw error
        }
    }
    
    private func updateUserProfileWithAppleData(email: String, fullName: String) async {
        // Update the user's profile with Apple-provided data if available
        // This is particularly useful for first-time sign-ins
        do {
            guard let userId = self.session?.user.id else { return }
            
            // Check if profile already exists and has display name
            if let existingProfile = try? await ProfileService.shared.fetchCurrentUserProfileAsync(),
               let displayName = existingProfile.display_name,
               !displayName.isEmpty {
                print("[AuthService] Profile already has display name, skipping Apple data update")
                return
            }
            
            // Update profile with Apple-provided information
            try await client?
                .from("profiles")
                .update([
                    "display_name": fullName,
                    "email": email
                ])
                .eq("id", value: userId)
                .execute()
            
            print("[AuthService] Updated profile with Apple data: name=\(fullName), email=\(email)")
            
        } catch {
            print("[AuthService] Failed to update profile with Apple data: \(error)")
            // Don't throw here as this is not critical to the sign-in flow
        }
    }
    
    private func updateUserProfileWithGoogleData(email: String, fullName: String, profileImageURL: String?) async {
        // Update the user's profile with Google-provided data if available
        // This is particularly useful for first-time sign-ins
        do {
            guard let userId = self.session?.user.id else { return }
            
            // Check if profile already exists and has display name
            if let existingProfile = try? await ProfileService.shared.fetchCurrentUserProfileAsync(),
               let displayName = existingProfile.display_name,
               !displayName.isEmpty {
                print("[AuthService] Profile already has display name, skipping Google data update")
                return
            }
            
            // Prepare update data
            var updateData: [String: String?] = [
                "display_name": fullName,
                "email": email
            ]
            
            // Add profile image URL if available
            if let profileImageURL = profileImageURL {
                updateData["profile_image_url"] = profileImageURL
            }
            
            // Update profile with Google-provided information
            try await client?
                .from("profiles")
                .update(updateData)
                .eq("id", value: userId)
                .execute()
            
            print("[AuthService] Updated profile with Google data: name=\(fullName), email=\(email)")
            
        } catch {
            print("[AuthService] Failed to update profile with Google data: \(error)")
            // Don't throw here as this is not critical to the sign-in flow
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
