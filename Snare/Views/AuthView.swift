import SwiftUI

struct AuthView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
    
    var body: some View {
        Group {
            if authViewModel.isAuthenticated {
                // Show appropriate screen based on auth state
                switch authViewModel.authState {
                case .onboarding:
                    MusicPlatformSelectionView()
                case .connectingPlatform:
                    PlatformConnectingView()
                default:
                    // Main app content is handled by ContentView
                    EmptyView()
                }
            } else {
                // Auth form
                loginSignupView
            }
        }
    }
    
    var loginSignupView: some View {
        NavigationView {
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
                        .frame(width: 100, height: 100)
                        .foregroundColor(.white)
                    
                    // App name
                    Text("Snare")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    Text("Catch the beat with friends")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.8))
                        .padding(.bottom, 20)
                    
                    // Auth form
                    VStack(spacing: 20) {
                        if isSignUp {
                            TextField("Username", text: $username)
                                .textFieldStyle(RoundedTextFieldStyle())
                        }
                        
                        TextField("Email", text: $email)
                            .textFieldStyle(RoundedTextFieldStyle())
                            .disableAutocorrection(true)
                            .autocapitalization(.none)
                            .keyboardType(.emailAddress)
                        
                        SecureField("Password", text: $password)
                            .textFieldStyle(RoundedTextFieldStyle())
                    }
                    .padding(.horizontal, 30)
                    
                    // Error message
                    if let error = authViewModel.error {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding(.horizontal)
                    }
                    
                    // Action button
                    Button(action: performAuth) {
                        Text(isSignUp ? "Sign Up" : "Log In")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.purple)
                            .cornerRadius(10)
                    }
                    .padding(.horizontal, 30)
                    .disabled(email.isEmpty || password.isEmpty || (isSignUp && username.isEmpty))
                    
                    // Toggle auth mode
                    Button(action: { isSignUp.toggle() }) {
                        Text(isSignUp ? "Already have an account? Log In" : "Don't have an account? Sign Up")
                            .font(.callout)
                            .foregroundColor(.white)
                    }
                    
                    Spacer()
                }
                .padding(.top, 60)
            }
        }
    }
    
    private func performAuth() {
        if isSignUp {
            authViewModel.signUp(email: email, password: password, username: username)
        } else {
            authViewModel.signIn(email: email, password: password)
        }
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
                        .font(.system(size: 16, weight: .medium))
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
                    authViewModel.authState = .onboarding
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

struct RoundedTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding()
            .background(Color.white.opacity(0.2))
            .cornerRadius(10)
            .foregroundColor(.white)
            .accentColor(.white)
    }
}

#Preview {
    AuthView()
        .environmentObject(AuthViewModel())
} 