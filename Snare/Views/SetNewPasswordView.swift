import SwiftUI
import Supabase

struct SetNewPasswordView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var isLoading = false
    @State private var error: String?
    @State private var success = false
    
    let tokens: (accessToken: String, refreshToken: String)
    
    var body: some View {
        NavigationView {
            VStack(spacing: 30) {
                if success {
                    // Success state
                    VStack(spacing: 20) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 80))
                            .foregroundColor(.green)
                        
                        Text("Password Updated")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("Your password has been successfully updated. You can now sign in with your new password.")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        Button("Continue") {
                            // Clear the password reset state
                            DeepLinkService.shared.shouldShowPasswordReset = false
                            DeepLinkService.shared.passwordResetTokens = nil
                            dismiss()
                        }
                        .buttonStyle(PlainButtonStyle())
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 20)
                        .background(Color.blue)
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                } else {
                    // Input state
                    VStack(spacing: 20) {
                        Image(systemName: "lock.circle")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)
                        
                        Text("Set New Password")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("Enter your new password below.")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        SecureField("New Password", text: $newPassword)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .padding(.horizontal)
                        
                        SecureField("Confirm Password", text: $confirmPassword)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .padding(.horizontal)
                        
                        if let error = error {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(.horizontal)
                        }
                        
                        Button(action: updatePassword) {
                            HStack {
                                Spacer()
                                if isLoading {
                                    HStack {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                        Text("Updating...")
                                    }
                                } else {
                                    Text("Update Password")
                                }
                                Spacer()
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(canUpdate ? Color.blue : Color.gray)
                            .cornerRadius(12)
                        }
                        .disabled(!canUpdate || isLoading)
                        .padding(.horizontal)
                    }
                }
                
                Spacer()
            }
            .padding(.top, 50)
            .navigationTitle("Reset Password")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                if !success {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Cancel") {
                            // Clear the password reset state
                            DeepLinkService.shared.shouldShowPasswordReset = false
                            DeepLinkService.shared.passwordResetTokens = nil
                            dismiss()
                        }
                    }
                }
            }
        }
        .task {
            await setSessionWithTokens()
        }
    }
    
    private var canUpdate: Bool {
        !newPassword.isEmpty && 
        newPassword == confirmPassword && 
        newPassword.count >= 6
    }
    
    private func setSessionWithTokens() async {
        print("🔑 [SetNewPasswordView] Setting session with reset tokens")
        
        do {
            // Set the session in the Supabase client using AuthService
            try await AuthService.shared.setSessionWithTokens(
                accessToken: tokens.accessToken, 
                refreshToken: tokens.refreshToken
            )
            
            print("🔑 [SetNewPasswordView] Session set successfully")
        } catch {
            print("❌ [SetNewPasswordView] Failed to set session: \(error)")
            await MainActor.run {
                self.error = "Failed to initialize password reset session"
            }
        }
    }
    
    private func updatePassword() {
        guard canUpdate else { return }
        
        print("🔑 [SetNewPasswordView] Updating password")
        isLoading = true
        error = nil
        
        Task {
            do {
                try await AuthService.shared.updatePassword(newPassword: newPassword)
                await MainActor.run {
                    print("🔑 [SetNewPasswordView] Password updated successfully")
                    self.success = true
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    print("❌ [SetNewPasswordView] Failed to update password: \(error)")
                    self.error = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }
}

#Preview {
    SetNewPasswordView(tokens: ("sample_access_token", "sample_refresh_token"))
        .environmentObject(AuthViewModel())
}