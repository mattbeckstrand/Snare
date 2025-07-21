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
        // Check if configuration is valid
        guard AppConfig.shared.isConfigurationValid else {
            self.client = nil
            self.initializationError = AppConfig.shared.configurationError
            return
        }
        
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            self.client = nil
            self.initializationError = "Invalid Supabase URL in configuration"
            return
        }
        
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
        self.initializationError = nil
        
        // Try to restore existing session
        Task {
            await restoreSession()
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
        
        let session = try await client.auth.signIn(email: email, password: password)
        self.session = session
        return session
    }

    func signUp(email: String, password: String, username: String) async throws -> Session {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        let response = try await client.auth.signUp(
            email: email,
            password: password,
            data: ["username": AnyJSON.string(username)]
        )
        
        guard let session = response.session else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "User registration successful, but session is missing. Email confirmation might be required."])
        }
        
        self.session = session
        return session
    }

    func signOut() async throws {
        guard let client = client else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: initializationError ?? "Service not initialized"])
        }
        
        try await client.auth.signOut()
        self.session = nil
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

    func restoreSession() async {
        guard let client = client else { return }
        
        do {
            let session = try await client.auth.session
            await MainActor.run {
                self.session = session
                print("[AuthService] restored session for user: \(session.user.id)")
                // Now that we have a session, refresh platform authorizations so UI reflects connections
                MusicPlatformAuthViewModel.shared.refreshAuthorizations()
            }
        } catch {
            // Session restoration failed - user needs to sign in again
            await MainActor.run {
                self.session = nil
            }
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
}
