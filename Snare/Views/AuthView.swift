import SwiftUI
import AuthenticationServices

struct AuthView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
    @State private var showingTerms = false
    @State private var showingPrivacy = false
    // Username validation state
    @State private var usernameValidationError: UsernameValidationError? = nil
    @State private var isUsernameUnique: Bool = true
    @State private var isCheckingUsername: Bool = false
    @State private var attemptedSubmit: Bool = false
    
    var body: some View {
        Group {
            if authViewModel.isAuthenticated {
                // Show appropriate screen based on auth state
                switch authViewModel.authState {
                case .onboardingPlatform:
                    MusicPlatformConnectView(context: .onboarding)
                default:
                    EmptyView()
                }
            } else if authViewModel.pendingSignupEmail != nil {
                confirmationPendingView
            } else {
                // Auth form
                loginSignupView
            }
        }
        .sheet(isPresented: $authViewModel.showingPasswordReset) {
            PasswordResetView()
                .environmentObject(authViewModel)
        }
    }
    
    var loginSignupView: some View {
        ZStack {
            MonochromeBackground()
                .onTapGesture { hideKeyboard() }

            ScrollView {
                VStack(spacing: 24) {
                    header
                    
                    formFields
                    
                    errorAndForgotPassword
                    
                    Spacer(minLength: 20)
                    
                    actionButtons
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 20)
                .padding(.bottom, 60)
            }
        }
        .animation(.easeInOut, value: isSignUp)
    }

    // MARK: - View Components

    private var header: some View {
        VStack {
            BrandLogoView(size: 120)
            
            Text("Snare")
                .appTextStyle(.display)
                .foregroundColor(colorScheme == .light ? .black : .white)
                .tracking(1.5)
        }
        .padding(.top, 60)
        .padding(.bottom, 20)
    }

    private var formFields: some View {
        VStack(spacing: 16) {
            if isSignUp {
                usernameField
            }
            emailField
            passwordField
        }
    }
    
    private var errorAndForgotPassword: some View {
        VStack {
            if let error = authViewModel.error {
                errorView(error)
            }
            
            if !isSignUp {
                forgotPasswordButton
                    .padding(.top, authViewModel.error == nil ? 0 : 8)
            }
        }
    }

    private var confirmationPendingView: some View {
        VStack(spacing: 24) {
            Spacer()
            BrandLogoView(size: 96)
            if let email = authViewModel.pendingSignupEmail {
                Text("Confirm your email")
                    .appTextStyle(.title)
                Text("We've sent a confirmation link to \(email). Tap the link to finish creating your account. Then return to the app.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
            }
            Button(action: { authViewModel.resendConfirmationEmail() }) {
                Text(authViewModel.emailConfirmationResent ? "Confirmation email resent!" : "Resend email")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding()
            }
            .buttonStyle(.borderedProminent)
            .disabled(authViewModel.isLoading)

            Button("Back to Log In") { authViewModel.returnToLoginPrefillingEmail() }
            .font(.callout)
            .foregroundColor(.secondary)
            Spacer()
        }
        .padding()
    }
    
    private var actionButtons: some View {
        VStack(spacing: 18) {
            actionButton
            
            // Divider with "or" text
            HStack {
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(.secondary.opacity(0.3))
                Text("or")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(.secondary.opacity(0.3))
            }
            .padding(.vertical, 8)
            
            // Apple Sign In Button
            SignInWithAppleButton(customStyle: true) {
                try await handleAppleSignIn()
            }
            
            toggleAuthModeButton
            termsAndPrivacyLinks
        }
    }

    @ViewBuilder
    private var usernameField: some View {
        VStack(alignment: .leading, spacing: 5) {
            TextField("Username", text: $username)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .textFieldStyle(DarkModeTextFieldStyle())
                .submitLabel(.done)
                .onSubmit { hideKeyboard() }
                .onChange(of: username) { newValue in
                    validateUsernameInput(newValue)
                }
            
            usernameFeedbackView
                .padding(.leading, 4)
        }
    }

    @ViewBuilder
    private var usernameFeedbackView: some View {
        // Validation / uniqueness feedback
        if let validationError = usernameValidationError,
           shouldShowValidationError(for: validationError) {
            Text(validationError.errorDescription ?? "Invalid username")
                .font(.caption)
                .foregroundColor(.red)
                .frame(height: 15)
        } else if isCheckingUsername {
            HStack(spacing: 6) {
                ProgressView().scaleEffect(0.6)
                Text("Checking username…")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(height: 15)
        } else if !isUsernameUnique {
            Text("This username is already taken.")
                .font(.caption)
                .foregroundColor(.red)
                .frame(height: 15)
        } else {
            // Placeholder to prevent view jumping
            Spacer().frame(height: 15)
        }
    }
    
    private var emailField: some View {
        TextField("Email", text: $email)
            .textFieldStyle(DarkModeTextFieldStyle())
            .disableAutocorrection(true)
            .autocapitalization(.none)
            .keyboardType(.emailAddress)
            .submitLabel(.done)
            .onSubmit { hideKeyboard() }
            .onAppear {
                if let prefill = authViewModel.loginPrefillEmail, email.isEmpty {
                    email = prefill
                    authViewModel.loginPrefillEmail = nil
                }
            }
    }
    
    private var passwordField: some View {
        SecureField("Password", text: $password)
            .textFieldStyle(DarkModeTextFieldStyle())
            .submitLabel(.done)
            .onSubmit { hideKeyboard() }
    }

    private func errorView(_ error: String) -> some View {
        VStack {
            Text(error)
                .font(.caption)
                .foregroundColor(.red)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            if error.contains("session has expired") || error.contains("backgrounded") {
                Button("Try to Restore Session") {
                    authViewModel.retrySessionRestoration()
                }
                .font(.caption)
                .foregroundColor(.blue)
                .padding(.top, 4)
            }
        }
    }
    
    private var forgotPasswordButton: some View {
        Button("Forgot your password?") {
            authViewModel.showingPasswordReset = true
        }
        .font(.caption)
        .foregroundColor(.secondary)
    }

    private var actionButton: some View {
        Button(action: performAuth) {
            Text(isSignUp ? "Create Account" : "Log In")
                .fontWeight(.semibold)
                .foregroundColor(colorScheme == .light ? .white : .black)
                .frame(maxWidth: .infinity)
                .padding()
                .background(
                    disableActionButton
                    ? Color.gray
                    : (colorScheme == .light ? Color.black : Color.white)
                )
                .cornerRadius(12)
        }
        .disabled(disableActionButton)
        .animation(.easeInOut(duration: 0.2), value: disableActionButton)
    }
    
    private var toggleAuthModeButton: some View {
        Button(action: {
            withAnimation {
                isSignUp.toggle()
                authViewModel.error = nil // Clear error on mode switch
            }
        }) {
            Text(isSignUp ? "Already have an account? Log In" : "Don't have an account? Sign Up")
                .font(.callout)
                .foregroundColor(.primary)
        }
    }
    
    private func performAuth() {
        if isSignUp {
            attemptedSubmit = true
            // Guard against invalid username (extra safety)
            guard usernameValidationError == nil && isUsernameUnique else { return }
            authViewModel.signUp(email: email, password: password, username: username)
        } else {
            authViewModel.signIn(email: email, password: password)
        }
    }
    
    private func handleAppleSignIn() async throws {
        print("[AuthView] Apple Sign In button tapped")
        do {
            try await authViewModel.signInWithAppleNative()
            print("[AuthView] Apple Sign In completed successfully")
        } catch {
            print("[AuthView] Apple Sign In failed: \(error)")
            throw error
        }
    }

    // MARK: - Validation Helpers

    private var disableActionButton: Bool {
        if email.isEmpty || password.isEmpty { return true }
        if isSignUp {
            return username.isEmpty || usernameValidationError != nil || !isUsernameUnique || isCheckingUsername
        }
        return false
    }

    private func checkUsernameUniqueness(_ name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard UsernameValidator.isValid(trimmed) else {
            // If not valid, don't bother checking uniqueness
            await MainActor.run {
                isUsernameUnique = true
                isCheckingUsername = false
            }
            return
        }

        await MainActor.run {
            isCheckingUsername = true
        }

        do {
            let exists = try await ProfileService.shared.isUsernameTaken(trimmed, excludingUserId: nil)
            await MainActor.run {
                isUsernameUnique = !exists
                isCheckingUsername = false
            }
        } catch {
            // Fail open (assume unique) but stop spinner
            await MainActor.run {
                isUsernameUnique = true
                isCheckingUsername = false
            }
        }
    }

    // Validate username input and trigger uniqueness check
    private func validateUsernameInput(_ input: String) {
        // Reset attempted submit flag when user types
        attemptedSubmit = false
        switch UsernameValidator.validate(input) {
        case .success:
            usernameValidationError = nil
        case .failure(let error):
            if error == .isEmpty {
                // Only assign if we actually want to show it later
                usernameValidationError = .isEmpty
            } else {
                usernameValidationError = error
            }
        }

        // Uniqueness check only if passes basic validation (and not empty)
        if UsernameValidator.isValid(input) {
            Task { await checkUsernameUniqueness(input) }
        } else {
            // Reset uniqueness state
            isUsernameUnique = true
            isCheckingUsername = false
        }
    }

    // Determine if we should show 'username required' error
    private func shouldShowValidationError(for error: UsernameValidationError) -> Bool {
        if error != .isEmpty { return true }
        // Show 'required' only if user attempted to submit
        if attemptedSubmit { return true }
        // Or if other fields are filled (user is likely ready)
        if !email.isEmpty && !password.isEmpty { return true }
        return false
    }

    private var termsAndPrivacyLinks: some View {
        HStack(spacing: 4) {
            Button("Terms of Service") {
                showingTerms.toggle()
            }
            .font(.caption)
            .foregroundColor(.secondary)

            Text("and")
                .font(.caption)
                .foregroundColor(.secondary)

            Button("Privacy Policy") {
                showingPrivacy.toggle()
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .sheet(isPresented: $showingTerms) {
            SafariView(url: URL(string: "https://snaremusic.app/terms")!)
        }
        .sheet(isPresented: $showingPrivacy) {
            SafariView(url: URL(string: "https://snaremusic.app/privacy")!)
        }
    }
}

struct MusicPlatformSelectionView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        ZStack {
            // Background
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 30) {
                // App logo
                Image(systemName: "music.note.list")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 60, height: 60)
                    .foregroundColor(.accentColor)
                
                VStack(spacing: 16) {
                    Text("Choose Your Music Platform")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    Text("Connect with your preferred music streaming service to import your listening history.")
                        .appTextStyle(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                // Platform selection
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(authViewModel.availableMusicPlatforms.filter { $0.apiIdentifier == "apple_music" }) { platform in
                            MusicPlatformButton(
                                platform: platform,
                                isSelected: authViewModel.selectedPlatform?.id == platform.id,
                                action: {
                                    authViewModel.selectMusicPlatform(platform: platform)
                                }
                            )
                        }

                        // "Other" button
                        Button(action: {
                            authViewModel.selectOther()
                        }) {
                            HStack(spacing: 16) {
                                Image(systemName: "person.crop.circle.badge.questionmark")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 24, height: 24)
                                Text("Other")
                                    .font(.headline)
                                Spacer()
                            }
                            .padding()
                            .background(Color(.secondarySystemGroupedBackground))
                            .cornerRadius(10)
                        }
                        .foregroundColor(.primary)
                    }
                    .padding()
                }
                
                // Error message
                if let error = authViewModel.error {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.horizontal)
                    
                    // Show retry button for session expiration errors
                    if error.contains("session has expired") || error.contains("backgrounded") {
                        Button("Try to Restore Session") {
                            authViewModel.retrySessionRestoration()
                        }
                        .font(.caption)
                        .foregroundColor(.blue)
                        .padding(.top, 8)
                    }
                }
                
                // Continue button
                Button(action: {
                    authViewModel.connectToSelectedPlatform()
                }) {
                    Text("Continue")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.accentColor)
                        .cornerRadius(10)
                }
                .padding(.horizontal, 30)
                .disabled(authViewModel.selectedPlatform == nil)
                
                // Skip for now
                Button(action: {
                    // This would set a flag to remind the user later
                    authViewModel.authState = .complete
                }) {
                    Text("Skip for now")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 8)
                
                Spacer()
            }
            .padding(.top, 60)
        }
    }
}

struct MusicPlatformButton: View {
    var platform: MusicPlatform
    var isSelected: Bool
    var action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                // Platform icon
                if platform.apiIdentifier == "apple_music" {
                    Image(systemName: "applelogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                
                // Platform name
                Text(platform.name)
                    .font(.headline)
                
                Spacer()
                
                // Selection indicator
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.accentColor)
                }
            }
            .padding()
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color(.secondarySystemGroupedBackground))
            .cornerRadius(10)
        }
        .foregroundColor(.primary)
    }
}

struct PlatformConnectingView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        ZStack {
            // Background
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 30) {
                Spacer()
                
                // Progress indicator
                ProgressView()
                    .scaleEffect(1.5)
                    .progressViewStyle(CircularProgressViewStyle(tint: .accentColor))
                    .padding()
                
                VStack(spacing: 16) {
                    Text("Connecting to \(authViewModel.selectedPlatform?.name ?? "Music Service")")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)
                    
                    Text("Please wait while we securely connect to your music account...")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                Spacer()
                
                // Cancel button
                Button(action: {
                    authViewModel.isConnectingPlatform = false
                    authViewModel.authState = .onboardingPlatform
                }) {
                    Text("Cancel")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.bottom, 40)
            }
            .padding()
        }
    }
}

struct DarkModeTextFieldStyle: TextFieldStyle {
    @Environment(\.colorScheme) private var colorScheme
    
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding()
            .background(Color(.secondarySystemBackground))
            .cornerRadius(10)
            .foregroundColor(.primary)
            .accentColor(.primary)
    }
}

#Preview {
    AuthView()
        .environmentObject(AuthViewModel())
} 
