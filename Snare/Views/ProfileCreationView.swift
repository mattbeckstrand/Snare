import SwiftUI
import PhotosUI

struct ProfileCreationView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.colorScheme) private var colorScheme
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

    var body: some View {
        NavigationView {
            ZStack {
                MonochromeBackground()
                ScrollView {
                VStack(spacing: 28) {
                    Text("Create your profile")
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .padding(.bottom, 24)
                    
                    // Camera-First Profile Photo
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        if let image = profileImage {
                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 120, height: 120)
                                .clipShape(Circle())
                                .overlay(
                                    Circle()
                                        .stroke(Color.accentColor, lineWidth: 3)
                                )
                        } else {
                            // Camera-first placeholder UI
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color.accentColor.opacity(0.1), Color.accentColor.opacity(0.05)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: 120, height: 120)
                                        .overlay(
                                            Circle()
                                                .stroke(Color.accentColor.opacity(0.3), lineWidth: 2)
                                        )
                                    
                                    Image(systemName: "camera.fill")
                                        .font(.title)
                                        .foregroundColor(.accentColor)
                                }
                                
                                Text("Tap to add your profile picture")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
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
                                .lineLimit(3...6)
                            
                            Text("Share what music means to you or your favorite genres")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)
                        }
                    }
                    
                    if let error = error {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.callout)
                            .multilineTextAlignment(.center)
                    }
                    
                    Button(action: {
                        Task { await saveProfile() }
                    }) {
                        HStack {
                            if isSaving {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.9)
                            } else {
                                Text("Continue")
                                    .fontWeight(.semibold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isFormValid ? (colorScheme == .light ? Color.black : Color.white) : Color.gray)
                        )
                        .foregroundColor(colorScheme == .light ? .white : .black)
                    }
                    .disabled(!isFormValid || isSaving)
                    .animation(.easeInOut(duration: 0.2), value: isFormValid)
                    
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 24)
                }
            }
            .navigationBarHidden(true)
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
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard UsernameValidator.isValid(trimmed) else {
            isUsernameUnique = true
            return
        }

        isCheckingUsername = true
        defer { isCheckingUsername = false }

        do {
            let exists = try await ProfileService.shared.isUsernameTaken(trimmed, excludingUserId: authViewModel.user?.id)
            isUsernameUnique = !exists
        } catch {
            isUsernameUnique = true
        }
    }

    private func saveProfile() async {
        guard isFormValid else { return }
        
        isSaving = true
        error = nil
        
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Content filtering for username and bio
        let usernameFilterResult = ContentFilterService.shared.filterContent(trimmedUsername)
        if !usernameFilterResult.isAppropriate {
            error = usernameFilterResult.errorMessage ?? "Username contains inappropriate content"
            isSaving = false
            return
        }
        
        if !trimmedBio.isEmpty {
            let bioFilterResult = ContentFilterService.shared.filterContent(trimmedBio)
            if !bioFilterResult.isAppropriate {
                error = bioFilterResult.errorMessage ?? "Bio contains inappropriate content"
                isSaving = false
                return
            }
        }
        
        guard let userId = authViewModel.user?.id else {
            error = "Session error. Please try again."
            isSaving = false
            return
        }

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
            // Profile completed, server step now set to "platform"; refresh and advance
            await authViewModel.refreshUser()
            await MainActor.run { authViewModel.authState = .onboardingPlatform }
        } catch {
            self.error = error.localizedDescription
            isSaving = false
        }
    }
}

struct CustomTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray4), lineWidth: 0.5)
                    )
            )
    }
}

