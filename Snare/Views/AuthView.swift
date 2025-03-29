import SwiftUI

struct AuthView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var username = ""
    
    var body: some View {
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