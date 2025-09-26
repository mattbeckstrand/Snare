import Foundation
import AuthenticationServices
import SwiftUI

/// Native Apple Sign In service using AuthenticationServices framework
/// Provides Face ID / Touch ID / Passcode authentication flow
@MainActor
class AppleSignInService: NSObject, ObservableObject {
    static let shared = AppleSignInService()
    
    // MARK: - Published Properties
    @Published var isLoading = false
    @Published var error: AppleSignInError?
    
    // MARK: - Private Properties
    private var authController: ASAuthorizationController?
    private var authContinuation: CheckedContinuation<AppleSignInCredential, Error>?
    
    // MARK: - Public Interface
    
    /// Programmatically trigger Apple Sign In without requiring a button tap
    /// Shows the native Apple authentication popup with Face ID / Touch ID
    func triggerAppleLogin() async throws -> AppleSignInCredential {
        print("[AppleSignInService] Starting programmatic Apple Sign In flow")
        
        guard !isLoading else {
            throw AppleSignInError.authenticationInProgress
        }
        
        isLoading = true
        error = nil
        
        defer {
            isLoading = false
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            self.authContinuation = continuation
            self.startAppleSignInFlow()
        }
    }
    
    /// Check if Apple Sign In is available on this device
    var isAppleSignInAvailable: Bool {
        return ASAuthorizationAppleIDProvider().authorisationState == .authorized ||
               ASAuthorizationAppleIDProvider().authorisationState == .notFound
    }
    
    /// Get the current authorization state for Apple ID
    func getAuthorizationState(for userID: String) -> ASAuthorizationAppleIDProvider.AuthorizationState {
        let provider = ASAuthorizationAppleIDProvider()
        return provider.authorisationState(forUserID: userID)
    }
    
    // MARK: - Private Implementation
    
    private func startAppleSignInFlow() {
        print("[AppleSignInService] Creating authorization request")
        
        let provider = ASAuthorizationAppleIDProvider()
        let request = provider.createRequest()
        
        // Request user's contact information (only available on first sign-in)
        request.requestedScopes = [.fullName, .email]
        
        authController = ASAuthorizationController(authorizationRequests: [request])
        authController?.delegate = self
        authController?.presentationContextProvider = self
        
        print("[AppleSignInService] Presenting authorization controller")
        authController?.performRequests()
    }
    
    private func handleAuthorizationSuccess(_ authorization: ASAuthorization) {
        print("[AppleSignInService] Authorization successful, processing credential")
        
        guard let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            let error = AppleSignInError.invalidCredential
            print("[AppleSignInService] Invalid credential type: \(error)")
            self.error = error
            authContinuation?.resume(throwing: error)
            return
        }
        
        // Extract the identity token (JWT)
        guard let identityTokenData = appleIDCredential.identityToken,
              let identityToken = String(data: identityTokenData, encoding: .utf8) else {
            let error = AppleSignInError.missingIdentityToken
            print("[AppleSignInService] Missing or invalid identity token: \(error)")
            self.error = error
            authContinuation?.resume(throwing: error)
            return
        }
        
        // Create our credential structure
        let credential = AppleSignInCredential(
            userID: appleIDCredential.user,
            email: appleIDCredential.email,
            fullName: appleIDCredential.fullName,
            identityToken: identityToken,
            authorizationCode: appleIDCredential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) },
            realUserStatus: appleIDCredential.realUserStatus
        )
        
        print("[AppleSignInService] Created credential for user: \(credential.userID.prefix(8))...")
        print("[AppleSignInService] Email: \(credential.email ?? "not provided")")
        print("[AppleSignInService] Full name: \(credential.fullName?.formatted() ?? "not provided")")
        print("[AppleSignInService] Identity token: \(identityToken.prefix(20))...")
        
        // TODO: Here you could decode the JWT identity token to extract claims
        // The identity token contains information like:
        // - iss (issuer): https://appleid.apple.com
        // - sub (subject): the user's unique Apple ID
        // - aud (audience): your app's bundle identifier  
        // - iat (issued at time), exp (expiration time)
        // - email, email_verified (if email scope was granted)
        //
        // Example JWT decoding (requires a JWT library):
        // let claims = try JWT.decode(identityToken, algorithm: .rs256(publicKey))
        
        authContinuation?.resume(returning: credential)
    }
    
    private func handleAuthorizationError(_ error: Error) {
        print("[AppleSignInService] Authorization failed: \(error)")
        
        let appleSignInError: AppleSignInError
        
        if let authError = error as? ASAuthorizationError {
            switch authError.code {
            case .canceled:
                appleSignInError = .userCanceled
            case .failed:
                appleSignInError = .authorizationFailed(authError.localizedDescription)
            case .invalidResponse:
                appleSignInError = .invalidResponse
            case .notHandled:
                appleSignInError = .notHandled
            case .unknown:
                appleSignInError = .unknown(authError.localizedDescription)
            @unknown default:
                appleSignInError = .unknown(authError.localizedDescription)
            }
        } else {
            appleSignInError = .unknown(error.localizedDescription)
        }
        
        self.error = appleSignInError
        authContinuation?.resume(throwing: appleSignInError)
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleSignInService: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        handleAuthorizationSuccess(authorization)
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        handleAuthorizationError(error)
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension AppleSignInService: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        // Get the key window for presenting the authorization UI
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first else {
            fatalError("No window available for Apple Sign In presentation")
        }
        return window
    }
}

// MARK: - Data Models

/// Credential information returned from successful Apple Sign In
struct AppleSignInCredential {
    /// Unique, stable user identifier from Apple
    let userID: String
    
    /// User's email address (only available on first sign-in)
    let email: String?
    
    /// User's full name (only available on first sign-in)
    let fullName: PersonNameComponents?
    
    /// JWT identity token for server verification
    let identityToken: String
    
    /// Authorization code for server-side token exchange
    let authorizationCode: String?
    
    /// Confidence level that the user is real
    let realUserStatus: ASUserDetectionStatus
    
    /// Formatted display name from PersonNameComponents
    var displayName: String? {
        guard let fullName = fullName else { return nil }
        return PersonNameComponentsFormatter().string(from: fullName)
    }
    
    /// Check if this appears to be a real user (not a bot/fake account)
    var isLikelyRealUser: Bool {
        return realUserStatus == .likelyReal
    }
}

/// Errors that can occur during Apple Sign In
enum AppleSignInError: LocalizedError {
    case authenticationInProgress
    case userCanceled
    case authorizationFailed(String)
    case invalidCredential
    case missingIdentityToken
    case invalidResponse
    case notHandled
    case unknown(String)
    
    var errorDescription: String? {
        switch self {
        case .authenticationInProgress:
            return "Apple Sign In is already in progress"
        case .userCanceled:
            return "User canceled Apple Sign In"
        case .authorizationFailed(let message):
            return "Apple Sign In failed: \(message)"
        case .invalidCredential:
            return "Invalid Apple ID credential received"
        case .missingIdentityToken:
            return "Apple Sign In did not provide an identity token"
        case .invalidResponse:
            return "Invalid response from Apple Sign In"
        case .notHandled:
            return "Apple Sign In request was not handled"
        case .unknown(let message):
            return "Unknown Apple Sign In error: \(message)"
        }
    }
}

/// Extension to help format PersonNameComponents
extension PersonNameComponents {
    func formatted() -> String {
        return PersonNameComponentsFormatter().string(from: self)
    }
}