import SwiftUI

struct ChangePasswordView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var successMessage: String?

    private let authService = AuthService.shared

    var body: some View {
        Form {
            Section(header: Text("Current Password")) {
                SecureField("Current Password", text: $currentPassword)
                    .textContentType(.password)
            }

            Section(header: Text("New Password")) {
                SecureField("New Password", text: $newPassword)
                    .textContentType(.newPassword)
                SecureField("Confirm New Password", text: $confirmPassword)
                    .textContentType(.newPassword)
            }

            if let errorMessage = errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundColor(.red)
                }
            }

            if let successMessage = successMessage {
                Section {
                    Text(successMessage)
                        .foregroundColor(.green)
                }
            }

            Section {
                Button {
                    Task { await changePassword() }
                } label: {
                    if isLoading {
                        ProgressView()
                    } else {
                        Text("Update Password")
                    }
                }
                .disabled(isLoading || !canSubmit)
            }
        }
        .navigationTitle("Change Password")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var canSubmit: Bool {
        !currentPassword.isEmpty && !newPassword.isEmpty && newPassword == confirmPassword
    }

    @MainActor
    private func changePassword() async {
        guard canSubmit else { return }
        isLoading = true
        errorMessage = nil
        successMessage = nil

        do {
            // Verify the user by attempting to sign in again with the current password
            guard let email = authService.session?.user.email else {
                throw NSError(domain: "ChangePassword", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unable to determine current user email."])
            }
            // Re-authenticate to ensure the current password is correct. If this throws, the password is wrong.
            _ = try await authService.signIn(email: email, password: currentPassword)

            // Now update the password
            try await authService.updatePassword(newPassword: newPassword)

            successMessage = "Password updated successfully."
            // Optionally dismiss after short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                dismiss()
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }
}

#Preview {
    NavigationStack {
        ChangePasswordView()
    }
} 