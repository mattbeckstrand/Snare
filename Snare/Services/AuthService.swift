import Foundation
import Combine
import Supabase
import SwiftUI

@MainActor
class AuthService {
    static let shared = AuthService()

    private let client: SupabaseClient
    var session: Any? // This is from the original SupabaseService, likely for session state

    private init() {
        guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else {
            fatalError("Supabase URL is invalid")
        }
        self.client = SupabaseClient(supabaseURL: supabaseUrl, supabaseKey: AppConfig.shared.supabaseAnonKey)
    }

    // MARK: - Authentication

    func getCurrentSession() -> Any? {
        return session
    }

    func signIn(email: String, password: String) async throws -> AuthResponse {
        // TODO: The return type from supabase-swift's signIn is a Session object. This reflection-based mapping is brittle and likely incorrect. Refactor to directly use the Session object and adapt the AuthResponse or call site.
        let result = try await client.auth.signIn(email: email, password: password)
        if let authResponse = result as? AuthResponse {
            return authResponse
        } else if let session = result as? UserAuth {
            return AuthResponse(session: session, error: nil)
        } else if let errorString = result as? String {
            return AuthResponse(session: nil, error: errorString)
        } else {
            // Fallback: try to extract session and error fields
            let mirror = Mirror(reflecting: result)
            var session: UserAuth? = nil
            var error: String? = nil
            for child in mirror.children {
                if child.label == "session", let s = child.value as? UserAuth {
                    session = s
                }
                if child.label == "error", let e = child.value as? String {
                    error = e
                }
            }
            return AuthResponse(session: session, error: error)
        }
    }

    func signUp(email: String, password: String) async throws -> AuthResponse {
        // TODO: Same as signIn, this reflection logic needs to be refactored.
        let result = try await client.auth.signUp(email: email, password: password)
        if let authResponse = result as? AuthResponse {
            return authResponse
        } else if let session = result as? UserAuth {
            return AuthResponse(session: session, error: nil)
        } else if let errorString = result as? String {
            return AuthResponse(session: nil, error: errorString)
        } else {
            let mirror = Mirror(reflecting: result)
            var session: UserAuth? = nil
            var error: String? = nil
            for child in mirror.children {
                if child.label == "session", let s = child.value as? UserAuth {
                    session = s
                }
                if child.label == "error", let e = child.value as? String {
                    error = e
                }
            }
            return AuthResponse(session: session, error: error)
        }
    }

    func signOut() -> AnyPublisher<Void, Error> {
        // TODO: Refactor this to use `client.auth.signOut()` and async/await.
        let url = URL(string: "\(AppConfig.shared.supabaseUrl)/auth/v1/logout")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(AppConfig.shared.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        request.addValue(AppConfig.shared.supabaseAnonKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map { _ in () }
            .handleEvents(receiveOutput: { [weak self] _ in
                self?.session = nil
            })
            .mapError { $0 as Error }
            .eraseToAnyPublisher()
    }
}
