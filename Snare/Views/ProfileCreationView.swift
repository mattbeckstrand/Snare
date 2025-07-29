import SwiftUI
import PhotosUI

struct ProfileCreationView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var firstName: String = ""
    @State private var lastName: String = ""
    @State private var bio: String = ""
    @State private var websiteLinks: [String] = [""]
    // Local validation state
    @State private var usernameValidationError: String? = nil
    @State private var isSaving = false
    @State private var error: String?
    @State private var profileImage: UIImage? = nil
    @State private var showingImagePicker = false
    @State private var selectedPhoto: PhotosPickerItem? = nil
    @State private var avatarUrl: String? = nil
    @State private var username: String = ""
    @State private var isCheckingUsername = false
    @State private var isUsernameUnique = true

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
        ScrollView {
                VStack(spacing: 28) {
                Text("Create your profile!")
                        .appTextStyle(.display)
                        .foregroundColor(.primary)
                        .padding(.bottom, 24)
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    if let image = profileImage {
                        Image(uiImage: image)
                            .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 100, height: 100)
                            .clipShape(Circle())
                                .overlay(Circle().stroke(Color.primary, lineWidth: 2))
                    } else {
                            Circle()
                                .fill(Color(.systemGray5))
                                .frame(width: 100, height: 100)
                                .overlay(
                        Image(systemName: "person.crop.circle")
                            .resizable()
                                        .scaledToFit()
                            .frame(width: 80, height: 80)
                                        .foregroundColor(.secondary)
                                )
                    }
                }
                .onChange(of: selectedPhoto) { newItem in
                    if let newItem = newItem {
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self), let uiImage = UIImage(data: data) {
                                profileImage = uiImage
                            }
                        }
                    }
                }
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Username", text: $username)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .padding()
                            .background(Color(.systemGray6))
                            .cornerRadius(12)
                            .foregroundColor(.primary)
                            .appTextStyle(.body)
                            .onChange(of: username) { newValue in
                                // Validate immediately
                                usernameValidationError = UsernameValidator.getValidationError(newValue)
                                Task {
                                    await checkUsernameUniqueness(newValue)
                                }
                            }
                        
                        // Show validation errors
                        if let validationError = usernameValidationError {
                            Text(validationError)
                                .font(.caption)
                                .foregroundColor(.red)
                        } else if isCheckingUsername {
                            HStack(spacing: 6) {
                                ProgressView().scaleEffect(0.7)
                                Text("Checking username...")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        } else if !isUsernameUnique && usernameValidationError == nil {
                            Text("This username is already taken.")
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                TextField("First Name", text: $firstName)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                        .foregroundColor(.primary)
                        .appTextStyle(.body)
                TextField("Last Name", text: $lastName)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                        .foregroundColor(.primary)
                        .appTextStyle(.body)
                TextField("Bio", text: $bio)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                        .foregroundColor(.primary)
                        .appTextStyle(.body)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Websites")
                            .appTextStyle(.headline)
                            .foregroundColor(.primary)
                        ForEach(websiteLinks.indices, id: \ .self) { idx in
                            HStack {
                                TextField("https://yourwebsite.com", text: $websiteLinks[idx])
                                    .padding(10)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(10)
                                    .foregroundColor(.primary)
                                    .appTextStyle(.secondary)
                                if websiteLinks.count > 1 {
                                    Button(action: { websiteLinks.remove(at: idx) }) {
                                        Image(systemName: "minus.circle.fill").foregroundColor(.red)
                                    }
                                }
                            }
                        }
                        Button(action: { self.websiteLinks.append("") }) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle")
                                Text("Add Link")
                            }
                            .font(.subheadline)
                            .foregroundColor(.black)
                        }
                    }
                    if let error = error {
                        Text(error)
                            .foregroundColor(.red)
                                .font(.callout)
                                .multilineTextAlignment(.center)
                    }
                    Button(action: {
                        Task {
                            await saveProfile()
                        }
                    }) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                                    .appTextStyle(.headline)
                                    .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                    .background((firstName.isEmpty || lastName.isEmpty || !UsernameValidator.isValid(username) || !isUsernameUnique) ? Color.gray : Color.black)
                                    .cornerRadius(12)
                        }
                    }
                        .disabled(firstName.isEmpty || lastName.isEmpty || isSaving || !UsernameValidator.isValid(username) || !isUsernameUnique)
                    Spacer()
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 40)
            }
            .onAppear {
                if let user = authViewModel.user {
                    self.username = user.username ?? ""
                    if let first = user.first_name, !first.isEmpty {
                        self.firstName = first
                        self.lastName = user.last_name ?? ""
                    } else {
                        // Parse existing display_name or name into first/last
                        let full = user.display_name ?? user.name ?? ""
                        let comps = full.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
                        if comps.count > 0 {
                            self.firstName = String(comps[0])
                        }
                        if comps.count > 1 {
                            self.lastName = String(comps[1])
                        }
                    }
                    self.bio = user.bio ?? ""
                    self.websiteLinks = user.website_links ?? [""]
                    if self.websiteLinks.isEmpty {
                        self.websiteLinks.append("")
                    }
                    self.avatarUrl = user.avatar_url
                }
            }
        }
    }


    private func checkUsernameUniqueness(_ username: String) async {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard UsernameValidator.isValid(trimmed) else {
            self.isUsernameUnique = true // Don't show uniqueness error for invalid usernames
            return
        }

        self.isCheckingUsername = true
        self.isUsernameUnique = true
        do {
            let exists = try await ProfileService.shared.isUsernameTaken(trimmed, excludingUserId: authViewModel.user?.id)
            await MainActor.run {
                self.isUsernameUnique = !exists
                self.isCheckingUsername = false
            }
        } catch {
            await MainActor.run {
                self.isUsernameUnique = true // Fail open
                self.isCheckingUsername = false
            }
        }
    }

    private func saveProfile() async {
        self.isSaving = true
        self.error = nil
        
        // Validate username using the new validator
        switch UsernameValidator.validate(username) {
        case .success(let validUsername):
            self.username = validUsername // Use the trimmed version
        case .failure(let validationError):
            self.error = validationError.localizedDescription
            self.isSaving = false
            return
        }

        guard let userId = authViewModel.user?.id else {
            self.error = "Could not find user ID. Please try again."
            self.isSaving = false
            return
        }
        do {
            var avatarUrlToSave: String? = self.avatarUrl
            if let image = self.profileImage {
                avatarUrlToSave = try? await ProfileService.shared.uploadProfileImage(image)
            }
            
            try await ProfileService.shared.completeOnboardingProfile(
                userId: userId,
                username: self.username,
                displayName: "\(self.firstName) \(self.lastName)".trimmingCharacters(in: .whitespaces),
                bio: self.bio,
                avatarUrl: avatarUrlToSave,
                websiteLinks: self.websiteLinks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            )
            
            // Call the async method directly since we're already in an async context
            await authViewModel.didCreateProfile()
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
            }
        }
        await MainActor.run {
            self.isSaving = false
        }
    }
} 
