import SwiftUI

struct PasswordResetView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 30) {
                if authViewModel.passwordResetSent {
                    // Success state
                    VStack(spacing: 20) {
                        Image(systemName: "envelope.circle.fill")
                            .font(.system(size: 80))
                            .foregroundColor(.green)
                        
                        Text("Check your email")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("We've sent a password reset link to:")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        
                        Text(authViewModel.passwordResetEmail)
                            .font(.body)
                            .fontWeight(.medium)
                            .padding(.bottom, 20)
                        
                        Button("Done") {
                            authViewModel.dismissPasswordReset()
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
                    }
                } else {
                    // Email input state
                    VStack(spacing: 20) {
                        Image(systemName: "lock.circle")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)
                        
                        Text("Reset your password")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("Enter your email address and we'll send you a link to reset your password.")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        TextField("Email", text: $authViewModel.passwordResetEmail)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .keyboardType(.emailAddress)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                            .padding(.horizontal)
                        
                        if let error = authViewModel.error {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(.horizontal)
                        }
                        
                        Button(action: {
                            authViewModel.resetPassword()
                        }) {
                            HStack {
                                Spacer()
                                if authViewModel.isLoading {
                                    HStack {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                        Text("Sending...")
                                    }
                                } else {
                                    Text("Send Reset Link")
                                }
                                Spacer()
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(authViewModel.passwordResetEmail.isEmpty ? Color.gray : Color.blue)
                            .cornerRadius(12)
                        }
                        .disabled(authViewModel.passwordResetEmail.isEmpty || authViewModel.isLoading)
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
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        authViewModel.dismissPasswordReset()
                        dismiss()
                    }
                }
            }
        }
    }
} 