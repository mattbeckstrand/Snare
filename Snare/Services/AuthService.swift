import Foundation
import Combine
import Supabase
import SwiftUI

@MainActor
class AuthService {
    static let shared = AuthService()

    private let client: SupabaseClient
    var session: Session?

    var authStateChanges: AsyncStream<(event: AuthChangeEvent, session: Session?)> {
        client.auth.authStateChanges
    }

    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
        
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
        let session = try await client.auth.signIn(email: email, password: password)
        self.session = session
        return session
    }

    func signUp(email: String, password: String, username: String) async throws -> Session {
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
        try await client.auth.signOut()
        self.session = nil
        // Reset local music provider state
        MusicPlatformAuthViewModel.shared.disconnectSpotify()
        MusicPlatformAuthViewModel.shared.disconnectAppleMusic()
    }

    func updatePassword(newPassword: String) async throws {
        // Supabase requires the user to be authenticated. This will update the current user password.
        let attributes = UserAttributes(password: newPassword)
        _ = try await client.auth.update(user: attributes)
    }

    // MARK: - Session Management
    
    private func restoreSession() async {
        do {
            let session = try await client.auth.session
            await MainActor.run {
                self.session = session
            }
        } catch {
            // No existing session, that's okay
            await MainActor.run {
                self.session = nil
            }
        }
    }
}
