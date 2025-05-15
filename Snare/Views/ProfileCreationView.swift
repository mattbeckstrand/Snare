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
                    VStack(spacing: 18) {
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
                            Button(action: { websiteLinks.append("") }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "plus.circle")
                                    Text("Add Link")
                                }
                                .font(.subheadline)
                                .foregroundColor(.black)
                            }
                        }
                    }
                    if let error = error {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.callout)
                            .multilineTextAlignment(.center)
                    }
                    Button(action: saveProfile) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(displayName.isEmpty ? Color.gray : Color.black)
                                .cornerRadius(12)
                        }
                    }
                    .disabled(displayName.isEmpty || isSaving)
                    Spacer()
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 40)
            }
        }
    }

    private func saveProfile() {
        isSaving = true
        error = nil
        Task {
            do {
                var avatarUrlToSave: String? = avatarUrl
                if let image = profileImage {
                    do {
                        avatarUrlToSave = try await SupabaseService.shared.uploadProfileImage(image)
                    } catch {
                        print("[DEBUG] Failed to upload profile image: \(error)")
                    }
                }
                // Clean up website links: remove empty, trim whitespace
                let cleanedLinks = websiteLinks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                try await SupabaseService.shared.updateUserProfileWithLinks(
                    bio: bio,
                    avatarUrl: avatarUrlToSave,
                    websiteLinks: cleanedLinks
                )
                await MainActor.run {
                    authViewModel.authState = .complete
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                }
            }
            await MainActor.run {
                isSaving = false
            }
        }
    }
} 