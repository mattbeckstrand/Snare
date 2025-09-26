import SwiftUI
import AuthenticationServices

/// SwiftUI Sign in with Apple button component
/// Provides a clean, reusable button that matches Apple's design guidelines
struct SignInWithAppleButton: View {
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
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: "applelogo")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                }
                
                Text(isLoading ? "Signing In..." : "Sign in with Apple")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Color.black)
            .cornerRadius(12)
        }
        .disabled(isLoading)
        .animation(.easeInOut(duration: 0.2), value: isLoading)
    }
}

/// Alternative style that matches Apple's official SignInWithAppleButton appearance
struct NativeStyleSignInWithAppleButton: View {
    let action: () -> Void
    let isLoading: Bool
    
    @Environment(\.colorScheme) private var colorScheme
    
    init(isLoading: Bool = false, action: @escaping () -> Void) {
        self.isLoading = isLoading
        self.action = action
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: buttonTextColor))
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: "applelogo")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(buttonTextColor)
                }
                
                Text(isLoading ? "Signing In..." : "Sign in with Apple")
                    .font(.system(size: 17, weight: .semibold))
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
        colorScheme == .dark ? Color.white : Color.black
    }
    
    private var buttonTextColor: Color {
        colorScheme == .dark ? Color.black : Color.white
    }
    
    private var buttonBorderColor: Color {
        colorScheme == .dark ? Color.gray.opacity(0.3) : Color.clear
    }
}

/// Wrapper that handles the Apple Sign In flow and integrates with the app's auth system
struct ConnectedSignInWithAppleButton: View {
    @StateObject private var appleSignInService = AppleSignInService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    let style: SignInWithAppleButtonStyle
    let onSuccess: ((AppleSignInCredential) -> Void)?
    let onError: ((Error) -> Void)?
    
    enum SignInWithAppleButtonStyle {
        case custom
        case native
    }
    
    init(
        style: SignInWithAppleButtonStyle = .native,
        onSuccess: ((AppleSignInCredential) -> Void)? = nil,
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
                SignInWithAppleButton(isLoading: appleSignInService.isAuthenticating) {
                    performAppleSignIn()
                }
            case .native:
                NativeStyleSignInWithAppleButton(isLoading: appleSignInService.isAuthenticating) {
                    performAppleSignIn()
                }
            }
        }
        .onChange(of: appleSignInService.authError?.localizedDescription) { errorDescription in
            if let errorDescription = errorDescription,
               let error = appleSignInService.authError {
                onError?(error)
                authViewModel.error = errorDescription
            }
        }
    }
    
    private func performAppleSignIn() {
        print("[ConnectedSignInWithAppleButton] Starting Apple Sign In")
        
        // Use the AuthViewModel's Apple Sign In method which handles the full flow
        authViewModel.signInWithApple()
        
        // Optional: Listen for credential details if custom handling is needed
        if onSuccess != nil {
            Task {
                do {
                    let credential = try await AppleSignInService.shared.triggerAppleLogin()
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

// MARK: - Preview

#Preview("Custom Style") {
    VStack(spacing: 20) {
        SignInWithAppleButton(isLoading: false) {
            print("Apple Sign In tapped")
        }
        
        SignInWithAppleButton(isLoading: true) {
            print("Apple Sign In tapped")
        }
    }
    .padding()
}

#Preview("Native Style") {
    VStack(spacing: 20) {
        NativeStyleSignInWithAppleButton(isLoading: false) {
            print("Apple Sign In tapped")
        }
        
        NativeStyleSignInWithAppleButton(isLoading: true) {
            print("Apple Sign In tapped")
        }
    }
    .padding()
}

#Preview("Connected Button") {
    ConnectedSignInWithAppleButton(style: .native)
        .environmentObject(AuthViewModel())
        .padding()
}
