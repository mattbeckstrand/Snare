import SwiftUI

struct ChangeUsernameView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var newUsername: String = ""
    @State private var validationError: String? = nil
    @State private var isChecking: Bool = false
    @State private var isUnique: Bool = true
    @State private var isSaving: Bool = false
    @State private var error: String? = nil

    var body: some View {
        Form {
            Section(header: Text("New Username")) {
                HStack {
                    TextField("Enter new username", text: $newUsername)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .onChange(of: newUsername) { value in
                            validate(value)
                            Task { await checkUniqueness(value) }
                        }
                }

                if let msg = validationError {
                    Text(msg)
                        .font(.caption)
                        .foregroundColor(.red)
                } else if isChecking {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.7)
                        Text("Checking username…").font(.caption).foregroundColor(.secondary)
                    }
                } else if !isUnique {
                    Text("This username is already taken.")
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }

            if let error = error {
                Section {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
        }
        .navigationTitle("Change Username")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: save) {
                    if isSaving { ProgressView() } else { Text("Save") }
                }
                .disabled(!canSave)
            }
        }
        .onAppear { newUsername = profileViewModel.user?.username ?? "" }
    }

    private var canSave: Bool {
        let trimmed = newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let unchanged = trimmed == (profileViewModel.user?.username ?? "")
        return !trimmed.isEmpty && validationError == nil && isUnique && !isChecking && !isSaving && !unchanged
    }

    private func validate(_ input: String) {
        validationError = UsernameValidator.getValidationError(input)
        // Additional content filter, mirror onboarding behavior
        if validationError == nil {
            let filter = ContentFilterService.shared.filterContent(input.trimmingCharacters(in: .whitespacesAndNewlines))
            if !filter.isAppropriate {
                validationError = filter.errorMessage ?? "Username contains inappropriate content"
            }
        }
    }

    private func checkUniqueness(_ input: String) async {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard UsernameValidator.isValid(trimmed) else {
            await MainActor.run { isUnique = true; isChecking = false }
            return
        }
        await MainActor.run { isChecking = true }
        defer { Task { await MainActor.run { isChecking = false } } }
        do {
            let currentId = profileViewModel.user?.id
            let exists = try await ProfileService.shared.isUsernameTaken(trimmed, excludingUserId: currentId)
            await MainActor.run { isUnique = !exists }
        } catch {
            // Fail-open to avoid blocking the user if network hiccups
            await MainActor.run { isUnique = true }
        }
    }

    private func save() {
        Task {
            isSaving = true
            error = nil
            let trimmed = newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
            do {
                try await profileViewModel.changeUsername(to: trimmed)
                await authViewModel.refreshUser()
                await MainActor.run { dismiss() }
            } catch {
                let message: String
                let err = error as NSError
                if err.localizedDescription.lowercased().contains("duplicate") || err.localizedDescription.lowercased().contains("unique") {
                    message = "That username is taken. Please choose a different one."
                } else {
                    message = error.localizedDescription
                }
                await MainActor.run { self.error = message }
            }
            await MainActor.run { isSaving = false }
        }
    }
}

#Preview {
    NavigationStack {
        ChangeUsernameView()
            .environmentObject(ProfileViewModel.shared)
            .environmentObject(AuthViewModel())
    }
}


