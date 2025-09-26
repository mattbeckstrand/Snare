import Foundation
import AuthenticationServices
import SwiftUI

/// Native Apple Sign In service using ASAuthorizationController
/// Supports Face ID, Touch ID, and passcode authentication
@MainActor
class AppleSignInService: NSObject, ObservableObject {
    static let shared = AppleSignInService()
    
    @Published var isAuthenticating = false
    @Published var authError: Error?
    
    private var authController: ASAuthorizationController?
    private var completion: ((Result<AppleSignInCredential, Error>) -> Void)?
    
    private override init() {
        super.init()
    }
    
    // MARK: - Public Methods
    
    /// Trigger Apple Sign In programmatically
    /// Shows the native Apple authentication popup with Face ID / Touch ID
    func triggerAppleLogin() async throws -> AppleSignInCredential {
        return try await withCheckedThrowingContinuation { continuation in
            triggerAppleLogin { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// Trigger Apple Sign In with completion handler
    func triggerAppleLogin(completion: @escaping (Result<AppleSignInCredential, Error>) -> Void) {
        print("[AppleSignInService] Starting Apple Sign In flow")
        
        guard !isAuthenticating else {
            completion(.failure(AppleSignInError.authenticationInProgress))
            return
        }
        
        self.completion = completion
        self.isAuthenticating = true
        self.authError = nil
        
        let appleIDProvider = ASAuthorizationAppleIDProvider()
        let request = appleIDProvider.createRequest()
        
        // Request user's full name and email (only available on first sign-in)
        request.requestedScopes = [.fullName, .email]
        
        let authController = ASAuthorizationController(authorizationRequests: [request])
        authController.delegate = self
        authController.presentationContextProvider = self
        
        self.authController = authController
        authController.performRequests()
    }
    
    /// Check if Apple Sign In is available on this device
    func isAppleSignInAvailable() -> Bool {
        // Apple Sign In is available on iOS 13+ devices
        if #available(iOS 13.0, *) {
            return true
        } else {
            return false
        }
    }
    
    /// Check credential state for a given Apple ID
    func checkCredentialState(for userID: String) async -> ASAuthorizationAppleIDProvider.CredentialState {
        return await withCheckedContinuation { continuation in
            let provider = ASAuthorizationAppleIDProvider()
            provider.getCredentialState(forUserID: userID) { state, error in
                continuation.resume(returning: state)
            }
        }
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension AppleSignInService: ASAuthorizationControllerDelegate {
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        print("[AppleSignInService] Authorization completed successfully")
        
        guard let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            let error = AppleSignInError.invalidCredentials
            print("[AppleSignInService] Invalid credential type: \(error)")
            completeAuthentication(with: .failure(error))
            return
        }
        
        // Extract credential information
        let credential = AppleSignInCredential(
            userID: appleIDCredential.user,
            fullName: appleIDCredential.fullName,
            email: appleIDCredential.email,
            identityToken: appleIDCredential.identityToken,
            authorizationCode: appleIDCredential.authorizationCode,
            realUserStatus: appleIDCredential.realUserStatus
        )
        
        print("[AppleSignInService] Successfully extracted credential for user: \(credential.userID.prefix(8))...")
        
        if let identityToken = credential.identityToken,
           let tokenString = String(data: identityToken, encoding: .utf8) {
            print("[AppleSignInService] Identity token available (length: \(tokenString.count))")
            // This JWT token can be sent to your backend for verification
            // It contains: iss, aud, exp, iat, sub, email, email_verified, etc.
        }
        
        completeAuthentication(with: .success(credential))
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        print("[AppleSignInService] Authorization failed with error: \(error)")
        
        let appleError: AppleSignInError
        if let authError = error as? ASAuthorizationError {
            switch authError.code {
            case .canceled:
                appleError = .userCanceled
            case .failed:
                appleError = .authenticationFailed(authError.localizedDescription)
            case .invalidResponse:
                appleError = .invalidResponse
            case .notHandled:
                appleError = .notHandled
            case .unknown:
                appleError = .unknown(authError.localizedDescription)
            @unknown default:
                appleError = .unknown(authError.localizedDescription)
            }
        } else {
            appleError = .unknown(error.localizedDescription)
        }
        
        completeAuthentication(with: .failure(appleError))
    }
    
    private func completeAuthentication(with result: Result<AppleSignInCredential, Error>) {
        isAuthenticating = false
        authController = nil
        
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

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension AppleSignInService: ASAuthorizationControllerPresentationContextProviding {
    
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        // Get the main window for presenting the authorization UI
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first else {
            fatalError("No window available for Apple Sign In presentation")
        }
        return window
    }
}

// MARK: - Models

/// Apple Sign In credential data
struct AppleSignInCredential {
    let userID: String
    let fullName: PersonNameComponents?
    let email: String?
    let identityToken: Data?
    let authorizationCode: Data?
    let realUserStatus: ASUserDetectionStatus
    
    /// Identity token as a JWT string
    var identityTokenString: String? {
        guard let identityToken = identityToken else { return nil }
        return String(data: identityToken, encoding: .utf8)
    }
    
    /// Authorization code as a string
    var authorizationCodeString: String? {
        guard let authorizationCode = authorizationCode else { return nil }
        return String(data: authorizationCode, encoding: .utf8)
    }
    
    /// Full name as formatted string
    var formattedFullName: String? {
        guard let fullName = fullName else { return nil }
        let formatter = PersonNameComponentsFormatter()
        formatter.style = .default
        return formatter.string(from: fullName)
    }
}

// MARK: - Errors

enum AppleSignInError: LocalizedError {
    case authenticationInProgress
    case invalidCredentials
    case userCanceled
    case authenticationFailed(String)
    case invalidResponse
    case notHandled
    case unknown(String)
    
    var errorDescription: String? {
        switch self {
        case .authenticationInProgress:
            return "Authentication is already in progress"
        case .invalidCredentials:
            return "Invalid Apple ID credentials received"
        case .userCanceled:
            return "User canceled Apple Sign In"
        case .authenticationFailed(let message):
            return "Apple Sign In failed: \(message)"
        case .invalidResponse:
            return "Invalid response from Apple Sign In"
        case .notHandled:
            return "Apple Sign In request was not handled"
        case .unknown(let message):
            return "Unknown Apple Sign In error: \(message)"
        }
    }
}

// MARK: - JWT Decoding Helper

extension AppleSignInCredential {
    /// Decode the identity token JWT payload
    /// This is useful for debugging or extracting additional user information
    func decodeIdentityToken() -> [String: Any]? {
        guard let tokenString = identityTokenString else { return nil }
        
        // JWT has 3 parts separated by dots: header.payload.signature
        let segments = tokenString.components(separatedBy: ".")
        guard segments.count == 3 else { return nil }
        
        let payloadSegment = segments[1]
        
        // Add padding if needed for Base64 decoding
        var base64 = payloadSegment
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        
        guard let data = Data(base64Encoded: base64),
              let json = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            return nil
        }
        
        return json
    }
}

/*
Example of JWT payload structure from Apple:
{
  "iss": "https://appleid.apple.com",
  "aud": "your.app.bundle.id",
  "exp": 1234567890,
  "iat": 1234567890,
  "sub": "001234.abcd1234.1234",
  "email": "user@example.com",
  "email_verified": "true"
}

To send the identity token to your backend for verification:
1. Send the identityTokenString to your server
2. Your server verifies the JWT signature using Apple's public keys
3. Extract user information from the verified token
4. Create or update user account in your system
*/
