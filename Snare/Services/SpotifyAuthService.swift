import Foundation
import Combine

#if canImport(UIKit)
import UIKit
#endif

#if canImport(AppKit)
import AppKit
#endif

class SpotifyAuthService {
    static let shared = SpotifyAuthService()
    
    private let clientId = AppConfig.shared.spotifyClientId
    private let redirectUri = AppConfig.shared.spotifyRedirectUri
    private let clientSecret = AppConfig.shared.spotifyClientSecret
    private let scopes = "user-read-private user-read-email user-top-read user-read-recently-played"
    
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
        // In a real app, this should be done on the server side
        // For demo purposes, we'll do it client-side
        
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
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectUri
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
        SecureStorage.saveTokens(accessToken: accessToken, refreshToken: refreshToken, platform: "spotify")
    }
    
    /// Get the tokens from the Keychain
    /// - Returns: A tuple containing the access token and refresh token, or nil if not found
    func getTokens() -> (accessToken: String, refreshToken: String)? {
        return SecureStorage.getTokens(forPlatform: "spotify")
    }
    
    /// Delete the tokens from the Keychain
    func deleteTokens() {
        SecureStorage.deleteTokens(forPlatform: "spotify")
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