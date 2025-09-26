import Foundation
import GoogleSignIn
import SwiftUI

/// Google Sign In service using GoogleSignIn SDK
/// Supports native Google authentication with profile data
@MainActor
class GoogleSignInService: NSObject, ObservableObject {
    static let shared = GoogleSignInService()
    
    @Published var isAuthenticating = false
    @Published var authError: Error?
    
    private var completion: ((Result<GoogleSignInCredential, Error>) -> Void)?
    
    private override init() {
        super.init()
        configureGoogleSignIn()
    }
    
    // MARK: - Configuration
    
    /// Configure Google Sign-In with client ID from Info.plist
    private func configureGoogleSignIn() {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let plist = NSDictionary(contentsOfFile: path),
              let clientId = plist["CLIENT_ID"] as? String else {
            // Fallback to Info.plist configuration
            guard let clientId = getClientIdFromInfoPlist() else {
                print("[GoogleSignInService] Error: No Google client ID found in GoogleService-Info.plist or Info.plist")
                return
            }
            let config = GIDConfiguration(clientID: clientId)
            GIDSignIn.sharedInstance.configuration = config
            return
        }
        
        let config = GIDConfiguration(clientID: clientId)
        
        GIDSignIn.sharedInstance.configuration = config
        print("[GoogleSignInService] Configured with client ID: \(clientId.prefix(20))...")
    }
    
    /// Get client ID from Info.plist as fallback
    private func getClientIdFromInfoPlist() -> String? {
        // Extract reversed client ID from URL schemes, then convert to normal client ID
        guard let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] else {
            return nil
        }
        
        for urlType in urlTypes {
            if let schemes = urlType["CFBundleURLSchemes"] as? [String] {
                for scheme in schemes {
                    if scheme.hasPrefix("com.googleusercontent.apps.") {
                        return convertReversedClientIdToClientId(scheme)
                    }
                }
            }
        }
        return nil
    }

    /// Convert reversed client ID (as used in URL scheme) into normal client ID string
    private func convertReversedClientIdToClientId(_ reversed: String) -> String? {
        let prefix = "com.googleusercontent.apps."
        guard reversed.hasPrefix(prefix) else { return nil }
        let suffix = String(reversed.dropFirst(prefix.count))
        return suffix + ".apps.googleusercontent.com"
    }
    
    // MARK: - Public Methods
    
    /// Trigger Google Sign In programmatically
    /// Shows the native Google authentication popup
    func triggerGoogleLogin() async throws -> GoogleSignInCredential {
        return try await withCheckedThrowingContinuation { continuation in
            triggerGoogleLogin { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Trigger Google Sign In with completion handler
    func triggerGoogleLogin(completion: @escaping (Result<GoogleSignInCredential, Error>) -> Void) {
        print("[GoogleSignInService] Starting Google Sign In flow")
        
        guard !isAuthenticating else {
            completion(.failure(GoogleSignInError.authenticationInProgress))
            return
        }
        
        guard GIDSignIn.sharedInstance.configuration != nil else {
            completion(.failure(GoogleSignInError.notConfigured))
            return
        }
        
        self.completion = completion
        self.isAuthenticating = true
        self.authError = nil
        
        // Get the root view controller for presentation
        guard let presentingViewController = getRootViewController() else {
            completeAuthentication(with: .failure(GoogleSignInError.noViewController))
            return
        }
        
        // Check if user is already signed in
        if let currentUser = GIDSignIn.sharedInstance.currentUser {
            print("[GoogleSignInService] User already signed in, refreshing tokens")
            refreshUserTokens(user: currentUser)
        } else {
            // Start new sign-in flow
            GIDSignIn.sharedInstance.signIn(withPresenting: presentingViewController) { [weak self] result, error in
                self?.handleSignInResult(result: result, error: error)
            }
        }
    }
    
    /// Sign out current user
    func signOut() {
        print("[GoogleSignInService] Signing out current user")
        GIDSignIn.sharedInstance.signOut()
    }
    
    /// Check if user is currently signed in
    func isSignedIn() -> Bool {
        return GIDSignIn.sharedInstance.currentUser != nil
    }
    
    /// Get current user if signed in
    func getCurrentUser() -> GoogleSignInCredential? {
        guard let user = GIDSignIn.sharedInstance.currentUser else { return nil }
        return createCredential(from: user)
    }
    
    /// Restore previous sign-in
    func restoreSignIn() async throws -> GoogleSignInCredential? {
        return try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.restorePreviousSignIn { [weak self] user, error in
                if let error = error {
                    continuation.resume(throwing: self?.mapGoogleError(error) ?? GoogleSignInError.unknown(error.localizedDescription))
                    return
                }
                
                if let user = user {
                    let credential = self?.createCredential(from: user)
                    continuation.resume(returning: credential)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
    
    // MARK: - Private Methods
    
    /// Handle sign-in result from Google
    private func handleSignInResult(result: GIDSignInResult?, error: Error?) {
        if let error = error {
            print("[GoogleSignInService] Sign-in failed with error: \(error)")
            completeAuthentication(with: .failure(mapGoogleError(error)))
            return
        }
        
        guard let result = result else {
            completeAuthentication(with: .failure(GoogleSignInError.invalidCredentials))
            return
        }
        
        let user = result.user
        print("[GoogleSignInService] Sign-in successful for user: \(user.userID?.prefix(8) ?? "unknown")...")
        
        let credential = createCredential(from: user)
        completeAuthentication(with: .success(credential))
    }
    
    /// Refresh tokens for current user
    private func refreshUserTokens(user: GIDGoogleUser) {
        user.refreshTokensIfNeeded { [weak self] user, error in
            if let error = error {
                print("[GoogleSignInService] Token refresh failed: \(error)")
                self?.completeAuthentication(with: .failure(self?.mapGoogleError(error) ?? GoogleSignInError.unknown(error.localizedDescription)))
                return
            }
            
            guard let user = user else {
                self?.completeAuthentication(with: .failure(GoogleSignInError.invalidCredentials))
                return
            }
            
            let credential = self?.createCredential(from: user)
            if let credential = credential {
                self?.completeAuthentication(with: .success(credential))
            } else {
                self?.completeAuthentication(with: .failure(GoogleSignInError.invalidCredentials))
            }
        }
    }
    
    /// Create credential object from Google user
    private func createCredential(from user: GIDGoogleUser) -> GoogleSignInCredential {
        return GoogleSignInCredential(
            userID: user.userID ?? "",
            fullName: user.profile?.name,
            givenName: user.profile?.givenName,
            familyName: user.profile?.familyName,
            email: user.profile?.email,
            profileImageURL: user.profile?.imageURL(withDimension: 200),
            idToken: user.idToken?.tokenString,
            accessToken: user.accessToken.tokenString
        )
    }
    
    /// Get root view controller for presentation
    private func getRootViewController() -> UIViewController? {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first else {
            return nil
        }
        return window.rootViewController
    }
    
    /// Map Google errors to our custom error types
    private func mapGoogleError(_ error: Error) -> GoogleSignInError {
        if let googleError = error as? GIDSignInError {
            switch googleError.code {
            case .canceled:
                return .userCanceled
            case .hasNoAuthInKeychain:
                return .noAuthInKeychain
            case .keychain:
                return .keychainError(googleError.localizedDescription)
            case .unknown:
                return .unknown(googleError.localizedDescription)
            @unknown default:
                return .unknown(googleError.localizedDescription)
            }
        }
        return .unknown(error.localizedDescription)
    }
    
    /// Complete authentication flow
    private func completeAuthentication(with result: Result<GoogleSignInCredential, Error>) {
        isAuthenticating = false
        
        switch result {
        case .success:
            authError = nil
        case .failure(let error):
            authError = error
        }
        
        completion?(result)
        completion = nil
    }
}

// MARK: - Models

/// Google Sign In credential data
struct GoogleSignInCredential {
    let userID: String
    let fullName: String?
    let givenName: String?
    let familyName: String?
    let email: String?
    let profileImageURL: URL?
    let idToken: String?
    let accessToken: String
    
    /// Profile image URL as string
    var profileImageURLString: String? {
        return profileImageURL?.absoluteString
    }
}

// MARK: - Errors

enum GoogleSignInError: LocalizedError {
    case authenticationInProgress
    case notConfigured
    case noViewController
    case invalidCredentials
    case userCanceled
    case noAuthInKeychain
    case keychainError(String)
    case unknown(String)
    
    var errorDescription: String? {
        switch self {
        case .authenticationInProgress:
            return "Google Sign In is already in progress"
        case .notConfigured:
            return "Google Sign In is not properly configured"
        case .noViewController:
            return "No view controller available for presentation"
        case .invalidCredentials:
            return "Invalid Google credentials received"
        case .userCanceled:
            return "User canceled Google Sign In"
        case .noAuthInKeychain:
            return "No authentication data found in keychain"
        case .keychainError(let message):
            return "Keychain error: \(message)"
        case .unknown(let message):
            return "Unknown Google Sign In error: \(message)"
        }
    }
}

/*
Usage Example:

// Programmatic sign-in
Task {
    do {
        let credential = try await GoogleSignInService.shared.triggerGoogleLogin()
        print("Signed in as: \(credential.fullName ?? "Unknown")")
        
        // Send idToken to backend for verification
        if let idToken = credential.idToken {
            // TODO: Send to your backend for verification
            // POST /auth/google-signin with { "idToken": idToken }
        }
    } catch {
        print("Sign-in failed: \(error)")
    }
}

// In SwiftUI button action
Button("Sign in with Google") {
    Task {
        try await GoogleSignInService.shared.triggerGoogleLogin()
    }
}
*/
