import SwiftUI

struct AuthView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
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
                    // Main app content is handled by ContentView
                    EmptyView()
                }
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
            // Tapping anywhere on the background will dismiss the keyboard
            Color(.systemBackground)
                .ignoresSafeArea()
                .onTapGesture {
                    hideKeyboard()
                }
            VStack(spacing: 30) {
                // App logo (add your logo to Assets as "logo_bw")
                Image("logo_bw")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 180, height: 180)
                // App name
                Text("Snare")
                    .appTextStyle(.display)
                    .foregroundColor(.primary)
                    .tracking(1.5)
                    .padding(.bottom, 20)
                // Auth form
                VStack(spacing: 20) {
                    if isSignUp {
                        TextField("Username", text: $username)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .textFieldStyle(DarkModeTextFieldStyle())
                            .submitLabel(.done)
                            .onSubmit { hideKeyboard() }
                            .onChange(of: username) { newValue in
                                validateUsernameInput(newValue)
                            }
                        // Validation / uniqueness feedback
                        VStack(alignment: .leading, spacing: 4) {
                            if let validationError = usernameValidationError,
                               shouldShowValidationError(for: validationError) {
                                Text(validationError.errorDescription ?? "Invalid username")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            } else if isCheckingUsername {
                                HStack(spacing: 6) {
                                    ProgressView().scaleEffect(0.6)
                                    Text("Checking username…")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            } else if !isUsernameUnique {
                                Text("This username is already taken.")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                        }
                    }
                    TextField("Email", text: $email)
                        .textFieldStyle(DarkModeTextFieldStyle())
                        .disableAutocorrection(true)
                        .autocapitalization(.none)
                        .keyboardType(.emailAddress)
                        .submitLabel(.done)
                        .onSubmit { hideKeyboard() }
                    SecureField("Password", text: $password)
                        .textFieldStyle(DarkModeTextFieldStyle())
                        .submitLabel(.done)
                        .onSubmit { hideKeyboard() }
                }
                .padding(.horizontal, 30)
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
                
                // Forgot password link (only show on login screen)
                if !isSignUp {
                    Button("Forgot your password?") {
                        authViewModel.showingPasswordReset = true
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 16)
                }
                
                // Action button
                Button(action: performAuth) {
                    Text(isSignUp ? "Sign Up" : "Log In")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.accentColor)
                        .cornerRadius(10)
                }
                .padding(.horizontal, 30)
                .disabled(disableActionButton)
                // Toggle auth mode
                Button(action: { isSignUp.toggle() }) {
                    Text(isSignUp ? "Already have an account? Log In" : "Don't have an account? Sign Up")
                        .font(.callout)
                        .foregroundColor(.primary)
                }
                Spacer()
            }
            .padding(.top, 60)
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
}

struct MusicPlatformSelectionView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(gradient: Gradient(colors: [Color.purple.opacity(0.8), Color.blue.opacity(0.8)]), 
                          startPoint: .top, 
                          endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack(spacing: 30) {
                // App logo
                Image(systemName: "music.note.list")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 60, height: 60)
                    .foregroundColor(.white)
                
                VStack(spacing: 16) {
                    Text("Choose Your Music Platform")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    Text("Connect with your preferred music streaming service to import your listening history.")
                        .appTextStyle(.body)
                        .foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                // Platform selection
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(authViewModel.availableMusicPlatforms) { platform in
                            MusicPlatformButton(
                                platform: platform,
                                isSelected: authViewModel.selectedPlatform?.id == platform.id,
                                action: {
                                    authViewModel.selectMusicPlatform(platform: platform)
                                }
                            )
                        }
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
                        .background(Color.purple)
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
                        .foregroundColor(.white.opacity(0.8))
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
                } else if platform.apiIdentifier == "spotify" {
                    Image(systemName: "dot.radiowaves.left.and.right")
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
                        .foregroundColor(.white)
                }
            }
            .padding()
            .background(isSelected ? Color.purple.opacity(0.8) : Color.white.opacity(0.2))
            .cornerRadius(10)
        }
        .foregroundColor(.white)
    }
}

struct PlatformConnectingView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(gradient: Gradient(colors: [Color.purple.opacity(0.8), Color.blue.opacity(0.8)]), 
                          startPoint: .top, 
                          endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack(spacing: 30) {
                Spacer()
                
                // Progress indicator
                ProgressView()
                    .scaleEffect(1.5)
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .padding()
                
                VStack(spacing: 16) {
                    Text("Connecting to \(authViewModel.selectedPlatform?.name ?? "Music Service")")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                    
                    Text("Please wait while we securely connect to your music account...")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.8))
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
                        .foregroundColor(.white.opacity(0.8))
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