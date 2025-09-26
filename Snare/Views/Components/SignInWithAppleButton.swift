import SwiftUI
import AuthenticationServices

/// SwiftUI wrapper for native "Sign in with Apple" button
/// Supports both system-provided button and custom styled button
struct SignInWithAppleButton: View {
    enum Style {
        case systemButton(ASAuthorizationAppleIDButton.ButtonType, ASAuthorizationAppleIDButton.Style)
        case customButton
    }
    
    let style: Style
    let action: () async throws -> Void
    
    @StateObject private var appleSignInService = AppleSignInService.shared
    @State private var isLoading = false
    @State private var showingError = false
    @Environment(\.colorScheme) private var colorScheme
    
    // MARK: - Initializers
    
    /// Create a Sign in with Apple button using the system-provided style
    /// - Parameters:
    ///   - type: The button type (signIn, continue, signUp)
    ///   - style: The visual style (black, white, whiteOutline)
    ///   - action: Async action to perform when authentication succeeds
    init(
        type: ASAuthorizationAppleIDButton.ButtonType = .signIn,
        style: ASAuthorizationAppleIDButton.Style = .black,
        action: @escaping () async throws -> Void
    ) {
        self.style = .systemButton(type, style)
        self.action = action
    }
    
    /// Create a custom styled Sign in with Apple button that matches the app's design
    /// - Parameter action: Async action to perform when authentication succeeds
    init(customStyle: Bool = true, action: @escaping () async throws -> Void) {
        self.style = .customButton
        self.action = action
    }
    
    // MARK: - Body
    
    var body: some View {
        Group {
            switch style {
            case .systemButton(let type, let buttonStyle):
                SystemAppleSignInButton(
                    type: type,
                    style: buttonStyle,
                    isLoading: isLoading,
                    onTap: handleSignIn
                )
            case .customButton:
                CustomAppleSignInButton(
                    isLoading: isLoading,
                    onTap: handleSignIn
                )
            }
        }
        .alert("Sign In Error", isPresented: $showingError) {
            Button("OK") { }
        } message: {
            if let error = appleSignInService.error {
                Text(error.localizedDescription)
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func handleSignIn() {
        guard !isLoading else { return }
        
        isLoading = true
        
        Task {
            do {
                print("[SignInWithAppleButton] Starting Apple Sign In")
                let credential = try await appleSignInService.triggerAppleLogin()
                print("[SignInWithAppleButton] Apple Sign In successful, executing action")
                
                // Execute the provided action with the credential
                try await action()
                
            } catch {
                print("[SignInWithAppleButton] Apple Sign In failed: \(error)")
                await MainActor.run {
                    showingError = true
                }
            }
            
            await MainActor.run {
                isLoading = false
            }
        }
    }
}

// MARK: - System Apple Sign In Button

private struct SystemAppleSignInButton: UIViewRepresentable {
    let type: ASAuthorizationAppleIDButton.ButtonType
    let style: ASAuthorizationAppleIDButton.Style
    let isLoading: Bool
    let onTap: () -> Void
    
    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(authorizationButtonType: type, authorizationButtonStyle: style)
        button.addTarget(context.coordinator, action: #selector(Coordinator.buttonTapped), for: .touchUpInside)
        return button
    }
    
    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {
        uiView.isEnabled = !isLoading
        uiView.alpha = isLoading ? 0.6 : 1.0
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap)
    }
    
    class Coordinator: NSObject {
        let onTap: () -> Void
        
        init(onTap: @escaping () -> Void) {
            self.onTap = onTap
        }
        
        @objc func buttonTapped() {
            onTap()
        }
    }
}

// MARK: - Custom Apple Sign In Button

private struct CustomAppleSignInButton: View {
    let isLoading: Bool
    let onTap: () -> Void
    
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: "applelogo")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
                
                Text(isLoading ? "Signing In..." : "Sign in with Apple")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.black.opacity(0.1), lineWidth: 1)
            )
        }
        .disabled(isLoading)
        .buttonStyle(AppleSignInButtonStyle())
    }
}

// MARK: - Custom Button Style

private struct AppleSignInButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
            .shadow(
                color: Color.black.opacity(0.15),
                radius: configuration.isPressed ? 4 : 8,
                x: 0,
                y: configuration.isPressed ? 2 : 4
            )
    }
}

// MARK: - Preview

#Preview("System Button") {
    VStack(spacing: 20) {
        SignInWithAppleButton(
            type: .signIn,
            style: .black
        ) {
            print("System button tapped")
        }
        .frame(height: 50)
        
        SignInWithAppleButton(
            type: .continue,
            style: .white
        ) {
            print("System continue button tapped")
        }
        .frame(height: 50)
    }
    .padding()
}

#Preview("Custom Button") {
    VStack(spacing: 20) {
        SignInWithAppleButton(customStyle: true) {
            print("Custom button tapped")
        }
        
        // Example with existing auth flow integration
        SignInWithAppleButton(customStyle: true) {
            // Example integration with existing AuthService
            let credential = try await AppleSignInService.shared.triggerAppleLogin()
            print("Got Apple credential: \(credential.userID)")
            
            // Here you would integrate with your existing auth flow:
            // try await AuthService.shared.signInWithAppleCredential(credential)
        }
    }
    .padding()
    .background(Color(.systemGray6))
}

// MARK: - Convenience Extensions

extension SignInWithAppleButton {
    /// Convenience initializer for quick integration with existing auth flow
    static func withAuthService(action: @escaping (AppleSignInCredential) async throws -> Void) -> some View {
        SignInWithAppleButton(customStyle: true) {
            let credential = try await AppleSignInService.shared.triggerAppleLogin()
            try await action(credential)
        }
    }
}