import SwiftUI
import PhotosUI

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // Form state
    @State private var displayName: String = ""
    @State private var bio: String = ""
    @State private var websiteLinks: [String] = [""]
    @State private var profileImage: UIImage? = nil
    @State private var selectedPhoto: PhotosPickerItem? = nil
    @State private var showingImagePicker = false
    @State private var isSaving = false
    @State private var showingDeleteConfirmation = false
    @State private var error: String?
    @State private var isDirty = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(colorScheme == .dark ? .black : .white).ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 32) {
                        // Profile Photo Section
                        profilePhotoSection
                        
                        // Basic Information
                        basicInfoSection
                        
                        // Website Links
                        websiteLinksSection
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(false)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: saveProfile) {
                        HStack(spacing: 4) {
                            if isSaving {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            } else {
                                Text("Save")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isSaving || displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.blue)
                        )
                    }
                    .disabled(isSaving || displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .offset(y: -4) // Move the button up by 4 points
                }
            }
        }
        .photosPicker(
            isPresented: $showingImagePicker, 
            selection: $selectedPhoto, 
            matching: .images
        )
        .onChange(of: displayName) { _ in
            isDirty = true
        }
        .onChange(of: profileViewModel.user) { newUser in
            guard !isDirty else { return }
            displayName = newUser?.displayName ?? ""
            bio = newUser?.bio ?? ""
            websiteLinks = newUser?.website_links?.filter { !$0.isEmpty } ?? [""]
            if websiteLinks.isEmpty { websiteLinks = [""] }
        }
        .onChange(of: selectedPhoto) { newItem in
            if let newItem {
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        profileImage = uiImage
                    }
                }
            }
        }
        .onAppear {
            loadCurrentProfileData()
        }
        .alert("Error", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            if let error = error {
                Text(error)
            }
        }
    }
    
    private var profilePhotoSection: some View {
        VStack(spacing: 16) {
            Button(action: { showingImagePicker = true }) {
                ZStack {
                    if let profileImage = profileImage {
                        Image(uiImage: profileImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 120, height: 120)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(Color.primary, lineWidth: 3)
                            )
                    } else {
                        ProfileAvatar.extraLarge(avatarUrl: profileViewModel.user?.avatarURL, userId: profileViewModel.user?.id)
                    }
                    
                    // Camera overlay
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Circle()
                                .fill(Color.primary)
                                .frame(width: 36, height: 36)
                                .overlay(
                                    Image(systemName: "camera.fill")
                                        .appTextStyle(.body)
                                        .foregroundColor(Color.primary == .black ? .white : .black)
                                )
                                .offset(x: -8, y: -8)
                        }
                    }
                }
                .frame(width: 120, height: 120)
            }
            
            Text("Tap to change photo")
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
        }
    }
    
    private var basicInfoSection: some View {
        VStack(spacing: 20) {
            // Name Field
            VStack(alignment: .leading, spacing: 8) {
                Text("Display Name")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                
                TextField("Enter your display name", text: $displayName)
                    .appTextStyle(.body)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color(.systemGray4), lineWidth: 1)
                            )
                    )
                    .foregroundColor(.primary)
            }
            
            // Bio Field
            VStack(alignment: .leading, spacing: 8) {
                Text("Bio")
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color(.systemGray4), lineWidth: 1)
                        )
                        .frame(minHeight: 100)
                    
                    TextEditor(text: $bio)
                        .appTextStyle(.body)
                        .foregroundColor(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color.clear)
                        .scrollContentBackground(.hidden)
                }
            }
        }
    }
    
    private var websiteLinksSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Website Links")
                .appTextStyle(.body)
                .foregroundColor(.primary)
            
            ForEach(websiteLinks.indices, id: \.self) { index in
                HStack(spacing: 12) {
                    TextField("https://yourwebsite.com", text: $websiteLinks[index])
                        .appTextStyle(.body)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.systemGray6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color(.systemGray4), lineWidth: 1)
                                )
                        )
                        .foregroundColor(.primary)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                    
                    if websiteLinks.count > 1 {
                        Button(action: { removeWebsiteLink(at: index) }) {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.red)
                        }
                    }
                }
            }
            
            if websiteLinks.count < 5 {
                Button(action: addWebsiteLink) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.primary)
                        
                        Text("Add Website Link")
                            .appTextStyle(.body)
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray3), lineWidth: 1.5)
                    )
                }
            }
        }
    }
    

    
    // MARK: - Helper Methods
    
    private func loadCurrentProfileData() {
        displayName = profileViewModel.user?.displayName ?? ""
        bio = profileViewModel.user?.bio ?? ""
        websiteLinks = profileViewModel.user?.website_links?.filter { !$0.isEmpty } ?? [""]
        
        // Ensure we always have at least one empty field for adding links
        if websiteLinks.isEmpty {
            websiteLinks = [""]
        }
    }
    
    private func addWebsiteLink() {
        websiteLinks.append("")
    }
    
    private func removeWebsiteLink(at index: Int) {
        websiteLinks.remove(at: index)
        
        // Ensure we always have at least one field
        if websiteLinks.isEmpty {
            websiteLinks = [""]
        }
    }
    
    private func saveProfile() {
        Task {
            isSaving = true
            error = nil
            
            // Filter out empty website links
            let filteredWebsiteLinks = websiteLinks
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            
            await profileViewModel.saveProfile(
                name: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                profileImage: profileImage,
                bio: bio,
                websiteLinks: filteredWebsiteLinks,
                authViewModel: authViewModel
            )
            
            await MainActor.run {
                isSaving = false
                
                if let error = profileViewModel.error {
                    self.error = error
                } else {
                    dismiss()
                }
            }
        }
    }
}

#Preview {
    EditProfileView()
        .environmentObject(ProfileViewModel.shared)
        .environmentObject(AuthViewModel())
} 