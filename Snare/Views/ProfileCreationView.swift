import SwiftUI
import PhotosUI

struct ProfileCreationView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var displayName: String = ""
    @State private var bio: String = ""
    @State private var websiteLinks: [String] = [""]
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
            Color.white.ignoresSafeArea()
        ScrollView {
                VStack(spacing: 28) {
                Text("Create your profile!")
                        .font(.system(size: 32, weight: .bold, design: .serif))
                        .foregroundColor(.black)
                    .padding(.top, 40)
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    if let image = profileImage {
                        Image(uiImage: image)
                            .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 100, height: 100)
                            .clipShape(Circle())
                                .overlay(Circle().stroke(Color.black, lineWidth: 2))
                    } else {
                            Circle()
                                .fill(Color(white: 0.95))
                                .frame(width: 100, height: 100)
                                .overlay(
                        Image(systemName: "person.crop.circle")
                            .resizable()
                                        .scaledToFit()
                            .frame(width: 80, height: 80)
                                        .foregroundColor(.black.opacity(0.15))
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
                            .background(Color(white: 0.97))
                            .cornerRadius(12)
                            .foregroundColor(.black)
                            .font(.system(size: 18, weight: .medium, design: .rounded))
                            .onChange(of: username) { newValue in
                                Task {
                                    await checkUsernameUniqueness(newValue)
                                }
                            }
                        if isCheckingUsername {
                            HStack(spacing: 6) {
                                ProgressView().scaleEffect(0.7)
                                Text("Checking username...")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        } else if !isUsernameUnique && isUsernameValid(username) {
                            Text("This username is already taken.")
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                TextField("Display Name", text: $displayName)
                        .padding()
                        .background(Color(white: 0.97))
                        .cornerRadius(12)
                        .foregroundColor(.black)
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                TextField("Bio", text: $bio)
                        .padding()
                        .background(Color(white: 0.97))
                        .cornerRadius(12)
                        .foregroundColor(.black)
                        .font(.system(size: 16, design: .rounded))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Websites")
                            .font(.headline)
                            .foregroundColor(.black)
                        ForEach(websiteLinks.indices, id: \ .self) { idx in
                            HStack {
                                TextField("https://yourwebsite.com", text: $websiteLinks[idx])
                                    .padding(10)
                                    .background(Color(white: 0.97))
                                    .cornerRadius(10)
                                    .foregroundColor(.black)
                                    .font(.system(size: 15, design: .rounded))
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
                                    .font(.headline)
                                    .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                    .background(displayName.isEmpty || !isUsernameValid(username) || !isUsernameUnique ? Color.gray : Color.black)
                                    .cornerRadius(12)
                        }
                    }
                        .disabled(displayName.isEmpty || isSaving || !isUsernameValid(username) || !isUsernameUnique)
                    Spacer()
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 40)
            }
            .onAppear {
                if let user = authViewModel.user {
                    self.username = user.username ?? ""
                    self.displayName = user.display_name ?? ""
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


    private func isUsernameValid(_ username: String) -> Bool {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let regex = "^[A-Za-z0-9_]{3,20}$"
        let isPlaceholder = ["commit", "diff", "fixme", "username", "user_"].contains { trimmed.lowercased().contains($0) }
        let matches = trimmed.range(of: regex, options: .regularExpression) != nil
        return !trimmed.isEmpty && matches && !isPlaceholder
    }

    private func checkUsernameUniqueness(_ username: String) async {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isUsernameValid(trimmed) else {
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
        guard isUsernameValid(username) else {
            self.error = "Please enter a valid username (3-20 letters, numbers, or underscores, no placeholders)."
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
                displayName: self.displayName,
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
