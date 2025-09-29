import SwiftUI
import PhotosUI

/// Modal view for post-authentication profile setup within the chat
struct PostAuthOnboardingModalView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var firstName: String = ""
    @State private var lastName: String = ""
    @State private var username: String = ""
    @State private var bio: String = ""
    
    // UI State
    @State private var isSaving = false
    @State private var error: String?
    @State private var profileImage: UIImage? = nil
    @State private var selectedPhoto: PhotosPickerItem? = nil
    @State private var avatarUrl: String? = nil
    
    // Validation State
    @State private var usernameValidationError: String? = nil
    @State private var isCheckingUsername = false
    @State private var isUsernameUnique = true
    
    let onComplete: () -> Void
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // Profile Image Section
                    VStack(spacing: 16) {
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Group {
                                if let image = profileImage {
                                    Image(uiImage: image)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 100, height: 100)
                                        .clipShape(Circle())
                                } else if let avatarUrl = avatarUrl, let url = URL(string: avatarUrl) {
                                    AsyncImage(url: url) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Circle()
                                            .fill(Color(.systemGray4))
                                            .overlay(
                                                Image(systemName: "person.fill")
                                                    .font(.system(size: 40))
                                                    .foregroundColor(.white)
                                            )
                                    }
                                    .frame(width: 100, height: 100)
                                    .clipShape(Circle())
                                } else {
                                    Circle()
                                        .fill(Color(.systemGray4))
                                        .frame(width: 100, height: 100)
                                        .overlay(
                                            VStack(spacing: 4) {
                                                Image(systemName: "camera.fill")
                                                    .font(.system(size: 24))
                                                    .foregroundColor(.white)
                                                Text("Add Photo")
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundColor(.white)
                                            }
                                        )
                                }
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        Text("Tap to change profile picture")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    
                    // Form Fields
                    VStack(spacing: 20) {
                        HStack(spacing: 12) {
                            TextField("First name", text: $firstName)
                                .textFieldStyle(CustomTextFieldStyle())
                            TextField("Last name", text: $lastName)
                                .textFieldStyle(CustomTextFieldStyle())
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("Username", text: $username)
                                .textFieldStyle(CustomTextFieldStyle())
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .onChange(of: username) { newValue in
                                    usernameValidationError = UsernameValidator.getValidationError(newValue)
                                    Task { await checkUsernameUniqueness(newValue) }
                                }
                            
                            if let error = usernameValidationError {
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.red)
                            } else if isCheckingUsername {
                                HStack(spacing: 4) {
                                    ProgressView().scaleEffect(0.6)
                                    Text("Checking...")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            } else if !isUsernameUnique {
                                Text("Username taken")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Bio (optional)", text: $bio, axis: .vertical)
                                .textFieldStyle(CustomTextFieldStyle())
                                .lineLimit(3...5)
                        }
                    }
                    
                    if let error = error {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.system(size: 14))
                            .padding(.horizontal)
                            .multilineTextAlignment(.center)
                    }
                    
                    // Save Button
                    Button(action: saveProfile) {
                        HStack {
                            if isSaving {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .foregroundColor(.white)
                            }
                            Text(isSaving ? "Saving..." : "Continue")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isFormValid ? Color.blue : Color.gray.opacity(0.3))
                        )
                    }
                    .disabled(!isFormValid || isSaving)
                    .animation(.easeInOut(duration: 0.2), value: isFormValid)
                    
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 24)
            }
            .navigationTitle("Set Up Profile")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear(perform: loadInitialUserData)
        .onChange(of: selectedPhoto, perform: handlePhotoChange)
    }
    
    // MARK: - Computed Properties
    
    private var isFormValid: Bool {
        !firstName.isEmpty && 
        !lastName.isEmpty && 
        UsernameValidator.isValid(username) && 
        isUsernameUnique && 
        !isCheckingUsername
    }
    
    // MARK: - Data Handling
    
    private func loadInitialUserData() {
        guard let user = authViewModel.user else { return }
        
        username = user.username ?? ""
        
        let fullName = user.display_name ?? user.name ?? ""
        let components = fullName.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        firstName = components.first.map(String.init) ?? ""
        lastName = components.count > 1 ? String(components[1]) : ""
        
        bio = user.bio ?? ""
        avatarUrl = user.avatar_url
    }
    
    private func handlePhotoChange(to newItem: PhotosPickerItem?) {
        guard let newItem = newItem else { return }
        Task {
            if let data = try? await newItem.loadTransferable(type: Data.self),
               let uiImage = UIImage(data: data) {
                await MainActor.run {
                    profileImage = uiImage
                }
            }
        }
    }

    private func checkUsernameUniqueness(_ username: String) async {
        guard UsernameValidator.isValid(username), username != authViewModel.user?.username else {
            await MainActor.run {
                isCheckingUsername = false
                isUsernameUnique = true
            }
            return
        }
        
        await MainActor.run {
            isCheckingUsername = true
            isUsernameUnique = true
        }
        
        do {
            let isTaken = try await ProfileService.shared.isUsernameTaken(username, excludingUserId: authViewModel.user?.id)
            await MainActor.run {
                isCheckingUsername = false
                isUsernameUnique = !isTaken // Invert the result since isUsernameTaken returns true if taken
            }
        } catch {
            await MainActor.run {
                isCheckingUsername = false
                isUsernameUnique = false
            }
        }
    }
    
    private func saveProfile() {
        guard isFormValid else { return }
        
        isSaving = true
        error = nil
        
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard let userId = authViewModel.user?.id else {
            error = "User not found"
            isSaving = false
            return
        }

        Task {
            do {
                var avatarUrlToSave = avatarUrl
                if let image = profileImage {
                    avatarUrlToSave = try await ProfileService.shared.uploadProfileImage(image)
                }
                
                try await ProfileService.shared.completeOnboardingProfile(
                    userId: userId,
                    username: trimmedUsername,
                    displayName: "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces),
                    bio: trimmedBio,
                    avatarUrl: avatarUrlToSave,
                    websiteLinks: []
                )
                
                await authViewModel.refreshUser()
                await MainActor.run {
                    isSaving = false
                    onComplete()
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    isSaving = false
                }
            }
        }
    }
}

#Preview {
    PostAuthOnboardingModalView(onComplete: {})
        .environmentObject(AuthViewModel())
}
