import SwiftUI

struct AuthView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var username = ""
    
    var body: some View {
        NavigationView {
            VStack(spacing: 30) {
                // Logo and title
                VStack(spacing: 20) {
                    Image("logo_bw")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 80, height: 80)
                    
                    Text("Snare")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    
                    Text(isSignUp ? "Create your account" : "Welcome back")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
                
                // Form
                VStack(spacing: 20) {
                    if isSignUp {
                        TextField("Username", text: $username)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                    }
                    
                    TextField("Email", text: $email)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .keyboardType(.emailAddress)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                    
                    SecureField("Password", text: $password)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    if let error = authViewModel.error {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                    }
                    
                    Button(action: {
                        if isSignUp {
                            authViewModel.signUp(email: email, password: password, username: username)
                        } else {
                            authViewModel.signIn(email: email, password: password)
                        }
                    }) {
                        HStack {
                            Spacer()
                            if authViewModel.isLoading {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .foregroundColor(.white)
                            } else {
                                Text(isSignUp ? "Sign Up" : "Sign In")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                        .foregroundColor(.white)
                        .frame(height: 50)
                        .background(
                            (email.isEmpty || password.isEmpty || (isSignUp && username.isEmpty)) 
                            ? Color.gray 
                            : Color.blue
                        )
                        .cornerRadius(12)
                    }
                    .disabled(email.isEmpty || password.isEmpty || (isSignUp && username.isEmpty) || authViewModel.isLoading)
                }
                .padding(.horizontal, 20)
                
                // Toggle between sign in and sign up
                Button(action: {
                    isSignUp.toggle()
                    authViewModel.error = nil
                }) {
                    Text(isSignUp ? "Already have an account? Sign In" : "Don't have an account? Sign Up")
                        .foregroundColor(.blue)
                }
                
                // Password reset
                if !isSignUp {
                    Button(action: {
                        authViewModel.showingPasswordReset = true
                    }) {
                        Text("Forgot password?")
                            .foregroundColor(.blue)
                    }
                }
                
                Spacer()
            }
            .padding()
            .sheet(isPresented: $authViewModel.showingPasswordReset) {
                PasswordResetView()
                    .environmentObject(authViewModel)
            }
        }
    }
}

#Preview {
    AuthView()
        .environmentObject(AuthViewModel())
} 