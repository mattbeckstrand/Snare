import Foundation
import SwiftUI

/// Example usage of the native Apple Sign In implementation
/// This file demonstrates how to use both the button component and programmatic triggers

class AppleSignInExamples {
    
    /// Example: Programmatic Apple Sign In trigger
    /// Call this method to show the Apple Sign In popup without user tapping a button
    static func triggerAppleLoginProgrammatically() async {
        do {
            print("[Example] Triggering Apple Sign In programmatically...")
            
            // This will show the native Apple authentication popup
            // with Face ID / Touch ID / passcode options
            let credential = try await AppleSignInService.shared.triggerAppleLogin()
            
            print("[Example] Apple Sign In successful!")
            print("User ID: \(credential.userID)")
            print("Email: \(credential.email ?? "Not provided")")
            print("Full Name: \(credential.formattedFullName ?? "Not provided")")
            
            // You can access the JWT identity token like this:
            if let identityToken = credential.identityTokenString {
                print("Identity Token (first 50 chars): \(String(identityToken.prefix(50)))...")
                
                // Decode the JWT payload for debugging
                if let payload = credential.decodeIdentityToken() {
                    print("JWT Payload: \(payload)")
                }
            }
            
            // Process the credential further if needed
            await processAppleCredential(credential)
            
        } catch {
            print("[Example] Apple Sign In failed: \(error.localizedDescription)")
        }
    }
    
    /// Example: Using Apple Sign In in a SwiftUI view
    static func createAppleSignInView() -> some View {
        VStack(spacing: 20) {
            // Option 1: Connected button that handles the full auth flow
            ConnectedSignInWithAppleButton(style: .native)
            
            // Option 2: Custom button with manual handling
            SignInWithAppleButton(isLoading: false) {
                Task {
                    await triggerAppleLoginProgrammatically()
                }
            }
            
            // Option 3: Custom button with callback handling
            ConnectedSignInWithAppleButton(
                style: .custom,
                onSuccess: { credential in
                    print("Success callback - User: \(credential.userID)")
                },
                onError: { error in
                    print("Error callback - Error: \(error.localizedDescription)")
                }
            )
        }
        .padding()
    }
    
    /// Example: Check if Apple Sign In is available
    static func checkAppleSignInAvailability() {
        let isAvailable = AppleSignInService.shared.isAppleSignInAvailable()
        print("[Example] Apple Sign In available: \(isAvailable)")
    }
    
    /// Example: Check credential state for existing user
    static func checkExistingUserCredentialState(userID: String) async {
        let state = await AppleSignInService.shared.checkCredentialState(for: userID)
        
        switch state {
        case .authorized:
            print("[Example] User \(userID) is still authorized")
        case .revoked:
            print("[Example] User \(userID) authorization was revoked")
        case .notFound:
            print("[Example] User \(userID) not found")
        case .transferred:
            print("[Example] User \(userID) was transferred to another team")
        @unknown default:
            print("[Example] Unknown credential state for user \(userID)")
        }
    }
    
    /// Example: Process Apple credential
    private static func processAppleCredential(_ credential: AppleSignInCredential) async {
        // This is where you would typically:
        // 1. Send the identity token to your backend
        // 2. Verify the token with Apple
        // 3. Create or retrieve user account
        // 4. Update local authentication state
        
        print("[Example] Processing Apple credential...")
        
        // Example of sending to backend (pseudo-code)
        /*
        if let identityToken = credential.identityTokenString {
            let request = BackendAuthRequest(
                provider: "apple",
                identityToken: identityToken,
                userID: credential.userID,
                email: credential.email,
                fullName: credential.formattedFullName
            )
            
            let response = try await backendService.authenticate(request)
            // Handle backend response...
        }
        */
        
        // For this app, we're using the AuthService integration
        do {
            let session = try await AuthService.shared.signInWithAppleNative()
            print("[Example] Successfully integrated with existing auth system")
        } catch {
            print("[Example] Failed to integrate with auth system: \(error)")
        }
    }
}

// MARK: - Usage in onboarding or other flows

extension OnboardingTools {
    /// Example: Adding Apple Sign In to onboarding tools
    /// This could be added to the OnboardingTools.swift if you want
    /// to support Apple Sign In during onboarding
    /*
    func signInWithApple() async throws -> String {
        let credential = try await AppleSignInService.shared.triggerAppleLogin()
        
        // Update onboarding state based on Apple credential
        if let email = credential.email {
            // Auto-fill profile data from Apple
            try await updateDisplayName(arguments: [
                "displayName": credential.formattedFullName ?? "Apple User"
            ])
        }
        
        return "✅ Signed in with Apple successfully!"
    }
    */
}

/*
IMPLEMENTATION NOTES:

1. Face ID / Touch ID Support:
   - This is automatically handled by ASAuthorizationController
   - Apple shows the appropriate biometric prompt based on device capabilities
   - Falls back to passcode if biometrics aren't available

2. Identity Token (JWT):
   - Contains verified user information from Apple
   - Should be sent to your backend for verification
   - Expires after 10 minutes, so process it quickly
   - Contains: iss, aud, exp, iat, sub, email, email_verified

3. First-time vs. Returning Users:
   - Email and full name are only provided on first sign-in
   - Subsequent sign-ins only provide the user ID
   - Store user data on first sign-in for future reference

4. Error Handling:
   - User cancellation is normal, don't treat as error in UI
   - Network issues should be retried
   - Invalid responses indicate app configuration issues

5. Credential State Monitoring:
   - Check credential state periodically for existing users
   - Handle revoked credentials by signing user out
   - Apple recommends checking on app launch and foreground

6. App Store Requirements:
   - Apps using Apple Sign In must offer it as the primary option
   - Cannot require additional info if Apple provides it
   - Must handle account deletion requests

7. Backend Integration:
   - Verify identity tokens server-side using Apple's public keys
   - Available at: https://appleid.apple.com/auth/keys
   - Check token signature, issuer, audience, and expiration
*/