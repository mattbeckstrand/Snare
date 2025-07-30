import Foundation
import Combine

#if canImport(UIKit)
import UIKit
#endif

#if canImport(AppKit)
import AppKit
#endif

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
    // Added playlist scopes so users (including Free accounts) can create playlists
    private let scopes = "user-read-private user-read-email user-top-read user-read-recently-played user-modify-playback-state user-read-playback-state playlist-modify-private playlist-modify-public"
    private let connectionService = PlatformConnectionService.shared
    private let authService = AuthService.shared
    
    private var state: String = UUID().uuidString
    private(set) var isAuthorized: Bool = false
    
    // MARK: - Client Credentials (App Token) Flow
    private var appAccessToken: String? = nil
    private var appTokenExpiration: Date? = nil
    
    private init() {}
    
    /// Start the Spotify OAuth flow - now checks quota first
    func authorize() async -> SpotifyAuthResult {
        print("[SpotifyAuth] Checking Spotify quota before starting OAuth...")
        
        let quotaStatus = await checkSpotifyQuota()
        
        if quotaStatus == "available" {
            print("[SpotifyAuth] Quota available - proceeding with full OAuth")
            openSpotifyOAuth()
            return .fullAccess
        } else {
            print("[SpotifyAuth] Quota full - user will be waitlisted")
            return .waitlisted
        }
    }
    
    /// Check if Spotify quota allows new full users
    private func checkSpotifyQuota() async -> String {
        do {
            let url = URL(string: "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/get-spotify-auth-status")!
            var request = URLRequest(url: url)
            request.addValue("Bearer \(AppConfig.shared.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
            
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(SpotifyQuotaResponse.self, from: data)
            
            print("[SpotifyAuth] Quota check result: \(response.status), count: \(response.count)/\(response.limit)")
            return response.status
        } catch {
            print("[SpotifyAuth] ❌ Error checking quota: \(error)")
            // On error, default to allowing (fail open)
            return "available"
        }
    }
    
    /// Open Spotify OAuth in Safari (extracted from original authorize method)
    private func openSpotifyOAuth() {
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
    
    /// Save the tokens to the database (for full access users)
    /// - Parameters:
    ///   - accessToken: The access token
    ///   - refreshToken: The refresh token
    ///   - expiresIn: The lifetime of the access token in seconds
    func saveTokens(accessToken: String, refreshToken: String, expiresIn: Int) async throws {
        guard let userId = authService.session?.user.id else {
            throw NSError(domain: "SpotifyAuthService", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let expiresAt = Date().addingTimeInterval(TimeInterval(expiresIn))
        
        try await connectionService.createOrUpdateConnection(
            userId: userId,
            platform: "spotify",
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt,
            status: "active"
        )
    }
    
    /// Save a waitlisted user (limited access, no tokens yet)
    func saveWaitlistUser() async throws {
        guard let userId = authService.session?.user.id else {
            throw NSError(domain: "SpotifyAuthService", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        // Create a connection record with waitlisted status but no tokens
        try await connectionService.createOrUpdateConnection(
            userId: userId,
            platform: "spotify",
            accessToken: "", // Empty for waitlisted users
            refreshToken: "",
            expiresAt: Date.distantFuture, // Far future date
            status: "waitlisted"
        )
        
        print("[SpotifyAuth] User added to waitlist: \(userId)")
    }
    
    /// Get the tokens from the database
    func getTokens() async throws -> PlatformConnection? {
        guard let userId = authService.session?.user.id else {
            print("[SpotifyAuthService] getTokens: No session user – returning nil")
            return nil
        }
        let connection = try await connectionService.getConnection(userId: userId, platform: "spotify")
        let found = connection != nil
        print("[SpotifyAuthService] getTokens: userId=\(userId) | connectionFound=\(found)")
        if found {
            await MainActor.run { self.isAuthorized = true }
        }
        return connection
    }
    
    /// Check if the current user is waitlisted for Spotify
    func isUserWaitlisted() async -> Bool {
        do {
            if let connection = try await getTokens() {
                return connection.status == "waitlisted"
            }
            return false
        } catch {
            return false
        }
    }
    
    /// Deactivates the connection in the database
    func deleteTokens() async throws {
        guard let userId = authService.session?.user.id else {
            // Or handle this case more gracefully
            throw NSError(domain: "SpotifyAuthService", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        try await connectionService.deactivateConnection(userId: userId, platform: "spotify")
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
        let url = URL(string: "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/spotify-token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(AppConfig.shared.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectUri
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
    }
    
    func getAccessToken() async -> String? {
        do {
            print("[SpotifyAuthService] getAccessToken called")
            if let connection = try await getTokens() {
                print("[SpotifyAuthService] getAccessToken: Found connection, expiresAt=\(String(describing: connection.tokenExpiresAt))")
                if shouldRefreshToken(connection: connection) {
                    do {
                        guard let refreshToken = connection.refreshToken else {
                            // Can't refresh without a refresh token.
                            return nil
                        }
                        // Use the existing refresh token to get a new access token
                        let newTokens = try await refreshAccessToken(refreshToken: refreshToken)
                        // Mark Spotify as authorized so UI updates after successful refresh
                        await MainActor.run {
                            MusicPlatformAuthViewModel.shared.isSpotifyAuthorized = true
                            self.isAuthorized = true
                        }
                        return newTokens.accessToken
                    } catch {
                        // If refresh fails, the user might need to log in again
                        return nil
                    }
                }
                // Token is still valid – mark Spotify as authorized so UI updates
                await MainActor.run {
                    MusicPlatformAuthViewModel.shared.isSpotifyAuthorized = true
                    self.isAuthorized = true
                }
                return connection.accessToken
            }
        } catch {
            // Handle or log error appropriately
        }
        return nil
    }
    
    private func shouldRefreshToken(connection: PlatformConnection) -> Bool {
        // Refresh if the token will expire in the next 60 seconds
        guard let expiresAt = connection.tokenExpiresAt else {
            // If there's no expiration date, assume it needs refresh (shouldn't happen for Spotify)
            return true
        }
        return expiresAt < Date().addingTimeInterval(60)
    }
    
    private func refreshAccessToken(refreshToken: String) async throws -> SpotifyTokenResponse {
        let url = URL(string: "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/spotify-token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(AppConfig.shared.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw SpotifyAuthError.tokenRefreshFailed
        }
        let tokenResponse = try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
        try await saveTokens(
            accessToken: tokenResponse.accessToken,
            refreshToken: tokenResponse.refreshToken ?? refreshToken,
            expiresIn: tokenResponse.expiresIn
        )
        return tokenResponse
    }
    
    func getAuthorizationURL() async throws -> URL {
        let redirectUri = AppConfig.shared.spotifyRedirectUri
        // Include playlist & playback scopes here as well so OAuth flow requests them
        let scope = "user-read-recently-played user-read-private user-read-email user-modify-playback-state user-read-playback-state playlist-modify-private playlist-modify-public"
        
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
        guard let connection = try await getTokens(), let refreshToken = connection.refreshToken else {
            throw SpotifyAuthError.noRefreshToken
        }
        
        let _ = try await refreshAccessToken(refreshToken: refreshToken)
        isAuthorized = true
    }
    
    /// Get the user's Spotify ID
    func getUserId() async -> String? {
        do {
            guard let accessToken = await getAccessToken() else { return nil }
            
            let url = URL(string: "https://api.spotify.com/v1/me")!
            var request = URLRequest(url: url)
            request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            
            let (data, _) = try await URLSession.shared.data(for: request)
            let userResponse = try JSONDecoder().decode(SpotifyUserResponse.self, from: data)
            return userResponse.id
        } catch {
            return nil
        }
    }
    
    /// Get an app-level access token using the client credentials flow
    func getAppAccessToken() async -> String? {
        // If we have a valid, non-expired token, return it
        if let token = appAccessToken, let expiration = appTokenExpiration, expiration > Date() {
            print("[SpotifyAuth] Using cached app token, expires: \(expiration)")
            return token
        }
        
        print("[SpotifyAuth] Requesting new app access token...")
        // Request a new token via edge function
        let url = URL(string: "https://azxbkaquruqaqralmiaz.supabase.co/functions/v1/spotify-token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(AppConfig.shared.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        
        do {
            // Use proper JSON serialization instead of raw string
            let body = ["grant_type": "client_credentials"]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            
            // Debug: Log what we're sending
            if let bodyString = String(data: request.httpBody ?? Data(), encoding: .utf8) {
                print("[SpotifyAuth] Sending JSON: \(bodyString)")
            }
            
            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                print("[SpotifyAuth] Edge function response status: \(httpResponse.statusCode)")
            }
            if let responseString = String(data: data, encoding: .utf8) {
                print("[SpotifyAuth] Edge function response: \(responseString)")
            }
            let tokenResponse = try JSONDecoder().decode(SpotifyAppTokenResponse.self, from: data)
            self.appAccessToken = tokenResponse.accessToken
            self.appTokenExpiration = Date().addingTimeInterval(TimeInterval(tokenResponse.expiresIn - 60)) // 60s buffer
            print("[SpotifyAuth] ✅ Successfully got app token, expires in \(tokenResponse.expiresIn)s")
            return tokenResponse.accessToken
        } catch {
            print("[SpotifyAuth] ❌ Failed to get app token: \(error)")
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

struct SpotifyUserResponse: Codable {
    let id: String
    let display_name: String?
}

// MARK: - Quota Check Types
enum SpotifyAuthResult {
    case fullAccess
    case waitlisted
}

struct SpotifyQuotaResponse: Codable {
    let status: String
    let count: Int
    let limit: Int
} 