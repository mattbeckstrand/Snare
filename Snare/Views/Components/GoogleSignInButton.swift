import SwiftUI
import GoogleSignIn

/// SwiftUI Google Sign In button component
/// Provides a clean, reusable button that matches Google's design guidelines
struct GoogleSignInButton: View {
    let action: () -> Void
    let isLoading: Bool
    
    init(isLoading: Bool = false, action: @escaping () -> Void) {
        self.isLoading = isLoading
        self.action = action
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color(.darkGray)))
                        .scaleEffect(0.8)
                } else {
                    // Google "G" logo
                    Image(systemName: "globe")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color(.darkGray))
                }
                
                Text(isLoading ? "Signing In..." : "Sign in with Google")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(.darkGray))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Color.white)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color(.systemGray4), lineWidth: 1)
            )
            .cornerRadius(12)
        }
        .disabled(isLoading)
        .animation(.easeInOut(duration: 0.2), value: isLoading)
    }
}

/// Alternative style that matches Google's official design more closely
struct NativeStyleGoogleSignInButton: View {
    let action: () -> Void
    let isLoading: Bool
    
    @Environment(\.colorScheme) private var colorScheme
    
    init(isLoading: Bool = false, action: @escaping () -> Void) {
        self.isLoading = isLoading
        self.action = action
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: buttonTextColor))
                        .scaleEffect(0.7)
                } else {
                    // Google "G" logo representation
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 20, height: 20)
                        
                        Text("G")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Color(red: 0.26, green: 0.52, blue: 0.96))
                    }
                }
                
                Text(isLoading ? "Signing In..." : "Sign in with Google")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(buttonTextColor)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(buttonBackgroundColor)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(buttonBorderColor, lineWidth: 1)
            )
            .cornerRadius(8)
        }
        .disabled(isLoading)
        .animation(.easeInOut(duration: 0.2), value: isLoading)
    }
    
    // MARK: - Style Properties
    
    private var buttonBackgroundColor: Color {
        colorScheme == .dark ? Color(.systemGray6) : Color.white
    }
    
    private var buttonTextColor: Color {
        colorScheme == .dark ? Color.primary : Color(.darkGray)
    }
    
    private var buttonBorderColor: Color {
        Color(.systemGray4)
    }
}

/// Material Design style Google Sign-In button
struct MaterialGoogleSignInButton: View {
    let action: () -> Void
    let isLoading: Bool
    
    init(isLoading: Bool = false, action: @escaping () -> Void) {
        self.isLoading = isLoading
        self.action = action
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                } else {
                    // Google's multicolor "G" logo
                    ZStack {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 22, height: 22)
                        
                        GoogleLogoView()
                            .frame(width: 18, height: 18)
                    }
                }
                
                Text(isLoading ? "Signing In..." : "Sign in with Google")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.20, green: 0.40, blue: 0.88)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .cornerRadius(12)
        }
        .disabled(isLoading)
        .animation(.easeInOut(duration: 0.2), value: isLoading)
    }
}

/// Simple Google "G" logo view
struct GoogleLogoView: View {
    var body: some View {
        ZStack {
            // This is a simplified representation of Google's logo
            // In production, you might want to use an actual Google logo image asset
            Text("G")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.26, green: 0.52, blue: 0.96), // Google Blue
                            Color(red: 0.85, green: 0.33, blue: 0.31), // Google Red
                            Color(red: 0.99, green: 0.74, blue: 0.18), // Google Yellow
                            Color(red: 0.20, green: 0.66, blue: 0.33)  // Google Green
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
    }
}

/// Wrapper that handles the Google Sign In flow and integrates with the app's auth system
struct ConnectedGoogleSignInButton: View {
    @StateObject private var googleSignInService = GoogleSignInService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    let style: GoogleSignInButtonStyle
    let onSuccess: ((GoogleSignInCredential) -> Void)?
    let onError: ((Error) -> Void)?
    
    enum GoogleSignInButtonStyle {
        case custom
        case native
        case material
    }
    
    init(
        style: GoogleSignInButtonStyle = .native,
        onSuccess: ((GoogleSignInCredential) -> Void)? = nil,
        onError: ((Error) -> Void)? = nil
    ) {
        self.style = style
        self.onSuccess = onSuccess
        self.onError = onError
    }
    
    var body: some View {
        Group {
            switch style {
            case .custom:
                GoogleSignInButton(isLoading: googleSignInService.isAuthenticating) {
                    performGoogleSignIn()
                }
            case .native:
                NativeStyleGoogleSignInButton(isLoading: googleSignInService.isAuthenticating) {
                    performGoogleSignIn()
                }
            case .material:
                MaterialGoogleSignInButton(isLoading: googleSignInService.isAuthenticating) {
                    performGoogleSignIn()
                }
            }
        }
        .onChange(of: googleSignInService.authError?.localizedDescription) { errorDescription in
            if let errorDescription = errorDescription,
               let error = googleSignInService.authError {
                onError?(error)
                authViewModel.error = errorDescription
            }
        }
    }
    
    private func performGoogleSignIn() {
        print("[ConnectedGoogleSignInButton] Starting Google Sign In")
        
        // Use the AuthViewModel's Google Sign In method which handles the full flow
        authViewModel.signInWithGoogle()
        
        // Optional: Listen for credential details if custom handling is needed
        if onSuccess != nil {
            Task {
                do {
                    let credential = try await GoogleSignInService.shared.triggerGoogleLogin()
                    await MainActor.run {
                        onSuccess?(credential)
                    }
                } catch {
                    await MainActor.run {
                        onError?(error)
                    }
                }
            }
        }
    }
}

/// Standalone programmatic Google Sign-In trigger function
/// Use this when you need to trigger Google Sign-In without a button UI
func triggerGoogleLogin() async throws -> GoogleSignInCredential {
    return try await GoogleSignInService.shared.triggerGoogleLogin()
}

// MARK: - Preview

#Preview("Custom Style") {
    VStack(spacing: 20) {
        GoogleSignInButton(isLoading: false) {
            print("Google Sign In tapped")
        }
        
        GoogleSignInButton(isLoading: true) {
            print("Google Sign In tapped")
        }
    }
    .padding()
}

#Preview("Native Style") {
    VStack(spacing: 20) {
        NativeStyleGoogleSignInButton(isLoading: false) {
            print("Google Sign In tapped")
        }
        
        NativeStyleGoogleSignInButton(isLoading: true) {
            print("Google Sign In tapped")
        }
    }
    .padding()
    .background(Color(.systemBackground))
}

#Preview("Material Style") {
    VStack(spacing: 20) {
        MaterialGoogleSignInButton(isLoading: false) {
            print("Google Sign In tapped")
        }
        
        MaterialGoogleSignInButton(isLoading: true) {
            print("Google Sign In tapped")
        }
    }
    .padding()
}

#Preview("All Styles") {
    VStack(spacing: 20) {
        GoogleSignInButton(isLoading: false) {
            print("Custom Google Sign In tapped")
        }
        
        NativeStyleGoogleSignInButton(isLoading: false) {
            print("Native Google Sign In tapped")
        }
        
        MaterialGoogleSignInButton(isLoading: false) {
            print("Material Google Sign In tapped")
        }
    }
    .padding()
}

#Preview("Connected Button") {
    ConnectedGoogleSignInButton(style: .native)
        .environmentObject(AuthViewModel())
        .padding()
}

/*
Usage Examples:

// Simple button
GoogleSignInButton {
    // Handle sign-in action
}

// Connected button with full auth flow integration
ConnectedGoogleSignInButton(style: .material) { credential in
    print("Signed in as: \(credential.fullName ?? "Unknown")")
} onError: { error in
    print("Sign-in failed: \(error.localizedDescription)")
}

// Programmatic trigger
Task {
    do {
        let credential = try await triggerGoogleLogin()
        print("Profile: \(credential.fullName ?? "N/A")")
        print("Email: \(credential.email ?? "N/A")")
        print("Image URL: \(credential.profileImageURLString ?? "N/A")")
        
        // Send idToken to backend for verification
        if let idToken = credential.idToken {
            // TODO: Send to your backend for verification
            // POST /auth/google-signin with { "idToken": idToken }
        }
    } catch {
        print("Sign-in failed: \(error)")
    }
}
*/
