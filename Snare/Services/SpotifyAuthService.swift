import Foundation
import Combine

#if canImport(UIKit)
import UIKit
#endif

#if canImport(AppKit)
import AppKit
#endif

struct SpotifyTokens: Codable {
    let accessToken: String
    let refreshToken: String
}

enum SpotifyAuthError: Error {
    case invalidURL
    case noRefreshToken
    case tokenRefreshFailed
}

@MainActor
final class SpotifyAuthService: @unchecked Sendable {
    static let shared = SpotifyAuthService()
    
    private let clientId = AppConfig.shared.spotifyClientId
    private let redirectUri = AppConfig.shared.spotifyRedirectUri
    private let clientSecret = AppConfig.shared.spotifyClientSecret
    private let scopes = "user-read-private user-read-email user-top-read user-read-recently-played"
    private let secureStorage = SecureStorage.shared
    
    private var state: String = UUID().uuidString
    private(set) var isAuthorized: Bool = false
    
    // MARK: - Client Credentials (App Token) Flow
    private var appAccessToken: String? = nil
    private var appTokenExpiration: Date? = nil
    
    private init() {}
    
    /// Start the Spotify OAuth flow
    func authorize() {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "show_dialog", value: "true")
        ]
        
        guard let url = components.url else { return }
        
        #if os(iOS)
        // Open the URL in Safari on iOS
        UIApplication.shared.open(url)
        #else
        // Handle other platforms (macOS, etc.) here
        NSWorkspace.shared.open(url)
        #endif
    }
    
    /// Handle the OAuth callback URL
    /// - Parameter url: The callback URL
    /// - Returns: A publisher that emits the authorization code or an error
    func handleCallback(url: URL) -> AnyPublisher<String, Error> {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let queryItems = components.queryItems,
              let code = queryItems.first(where: { $0.name == "code" })?.value else {
            return Fail(error: NSError(domain: "SpotifyAuthService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Error extracting authorization code"]))
                .eraseToAnyPublisher()
        }
        
        return Just(code)
            .setFailureType(to: Error.self)
            .eraseToAnyPublisher()
    }
    
    /// Exchange the authorization code for access and refresh tokens
    /// - Parameter code: The authorization code
    /// - Returns: A publisher that emits the token response or an error
    func exchangeCodeForToken(code: String) -> AnyPublisher<SpotifyTokenResponse, Error> {
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let authString = "\(clientId):\(clientSecret)".data(using: .utf8)!.base64EncodedString()
        request.addValue("Basic \(authString)", forHTTPHeaderField: "Authorization")
        
        let body = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectUri
        ]
        
        request.httpBody = body.map { key, value in
            "\(key)=\(value)"
        }.joined(separator: "&").data(using: .utf8)
        
        request.addValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: SpotifyTokenResponse.self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    /// Refresh the access token using the refresh token
    /// - Parameter refreshToken: The refresh token
    /// - Returns: A publisher that emits the token response or an error
    func refreshToken(refreshToken: String) -> AnyPublisher<SpotifyTokenResponse, Error> {
        let tokenEndpoint = "https://accounts.spotify.com/api/token"
        var request = URLRequest(url: URL(string: tokenEndpoint)!)
        request.httpMethod = "POST"
        
        // Create the authorization header
        let authString = "\(clientId):\(clientSecret)"
        if let authData = authString.data(using: .ascii) {
            let base64String = authData.base64EncodedString()
            request.setValue("Basic \(base64String)", forHTTPHeaderField: "Authorization")
        }
        
        // Create the request body
        let bodyParameters = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ]
        
        let bodyString = bodyParameters.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        request.httpBody = bodyString.data(using: .utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        // Make the request
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: SpotifyTokenResponse.self, decoder: JSONDecoder())
            .mapError { $0 as Error }
            .eraseToAnyPublisher()
    }
    
    /// Save the tokens to the Keychain
    /// - Parameters:
    ///   - accessToken: The access token
    ///   - refreshToken: The refresh token
    func saveTokens(accessToken: String, refreshToken: String) {
        secureStorage.saveTokens(
            tokens: SpotifyTokens(
                accessToken: accessToken,
                refreshToken: refreshToken
            ),
            service: "spotify"
        )
    }
    
    /// Get the tokens from the Keychain
    /// - Returns: A tuple containing the access token and refresh token, or nil if not found
    func getTokens() -> SpotifyTokens? {
        return secureStorage.getTokens(service: "spotify")
    }
    
    /// Delete the tokens from the Keychain
    func deleteTokens() {
        secureStorage.deleteTokens(service: "spotify")
    }
    
    // MARK: - Async Methods
    
    func handleCallbackAsync(url: URL) async throws -> String {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw NSError(domain: "SpotifyAuthService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid callback URL"])
        }
        return code
    }
    
    func exchangeCodeForTokenAsync(code: String) async throws -> SpotifyTokenResponse {
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let authString = "\(clientId):\(clientSecret)".data(using: .utf8)!.base64EncodedString()
        request.addValue("Basic \(authString)", forHTTPHeaderField: "Authorization")
        
        let body = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectUri
        ]
        
        request.httpBody = body.map { key, value in
            "\(key)=\(value)"
        }.joined(separator: "&").data(using: .utf8)
        
        request.addValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
    }
    
    func getAccessToken() async -> String? {
        if let tokens = secureStorage.getTokens(service: "spotify") {
            // Check if token needs refresh
            if shouldRefreshToken() {
                do {
                    let newTokens = try await refreshAccessToken(refreshToken: tokens.refreshToken)
                    return newTokens.accessToken
                } catch {
                    return nil
                }
            }
            return tokens.accessToken
        }
        return nil
    }
    
    private func shouldRefreshToken() -> Bool {
        // TODO: Implement token expiration check
        // This should check if the current token is close to expiring
        return false
    }
    
    private func refreshAccessToken(refreshToken: String) async throws -> SpotifyTokenResponse {
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let authString = "\(clientId):\(clientSecret)".data(using: .utf8)!.base64EncodedString()
        request.addValue("Basic \(authString)", forHTTPHeaderField: "Authorization")
        
        let body = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ]
        
        request.httpBody = body.map { key, value in
            "\(key)=\(value)"
        }.joined(separator: "&").data(using: .utf8)
        
        request.addValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
        
        // Save the new tokens
        if let refreshToken = response.refreshToken {
            _ = secureStorage.saveTokens(tokens: SpotifyTokens(
                accessToken: response.accessToken,
                refreshToken: refreshToken
            ), service: "spotify")
        }
        
        return response
    }
    
    func getAuthorizationURL() async throws -> URL {
        let redirectUri = AppConfig.shared.spotifyRedirectUri
        let scope = "user-read-recently-played user-read-private user-read-email"
        
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "state", value: state)
        ]
        
        guard let url = components.url else {
            throw SpotifyAuthError.invalidURL
        }
        
        return url
    }
    
    func refreshToken() async throws {
        guard let refreshToken = UserDefaults.standard.string(forKey: "spotify_refresh_token") else {
            throw SpotifyAuthError.noRefreshToken
        }
        
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        let credentials = "\(clientId):\(clientSecret)".data(using: .utf8)!
        let base64Credentials = credentials.base64EncodedString()
        request.setValue("Basic \(base64Credentials)", forHTTPHeaderField: "Authorization")
        
        let body = "grant_type=refresh_token&refresh_token=\(refreshToken)"
        request.httpBody = body.data(using: .utf8)
        
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
            
            UserDefaults.standard.set(response.accessToken, forKey: "spotify_access_token")
            if let newRefreshToken = response.refreshToken {
                UserDefaults.standard.set(newRefreshToken, forKey: "spotify_refresh_token")
            }
            
            isAuthorized = true
        } catch {
            throw SpotifyAuthError.tokenRefreshFailed
        }
    }
    
    /// Get an app-level access token using the client credentials flow
    func getAppAccessToken() async -> String? {
        // If we have a valid, non-expired token, return it
        if let token = appAccessToken, let expiration = appTokenExpiration, expiration > Date() {
            return token
        }
        // Request a new token
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let authString = "\(clientId):\(clientSecret)".data(using: .utf8)!.base64EncodedString()
        request.addValue("Basic \(authString)", forHTTPHeaderField: "Authorization")
        let body = "grant_type=client_credentials"
        request.httpBody = body.data(using: .utf8)
        request.addValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(SpotifyAppTokenResponse.self, from: data)
            self.appAccessToken = response.accessToken
            self.appTokenExpiration = Date().addingTimeInterval(TimeInterval(response.expiresIn - 60)) // 60s buffer
            return response.accessToken
        } catch {
            return nil
        }
    }
}

struct SpotifyTokenResponse: Codable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int
    let refreshToken: String?
    let scope: String
    
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
    }
}

struct SpotifyAppTokenResponse: Codable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
    }
} 