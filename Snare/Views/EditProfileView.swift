import SwiftUI
import PhotosUI

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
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
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 32) {
                        // Profile Photo Section
                        profilePhotoSection
                        
                        // Basic Information
                        basicInfoSection
                        
                        // Website Links
                        websiteLinksSection
                        
                        // Save Button
                        saveButton
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundColor(.black)
                }
            }
        }
        .photosPicker(
            isPresented: $showingImagePicker, 
            selection: $selectedPhoto, 
            matching: .images
        )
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
                                    .stroke(Color.black, lineWidth: 3)
                            )
                    } else {
                        AsyncImage(url: URL(string: profileViewModel.user?.avatarURL ?? "")) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Circle()
                                .fill(Color.gray.opacity(0.1))
                                .overlay(
                                    Image(systemName: "person.crop.circle.fill")
                                        .font(.system(size: 50))
                                        .foregroundColor(.gray.opacity(0.5))
                                )
                        }
                        .frame(width: 120, height: 120)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.black, lineWidth: 2)
                        )
                    }
                    
                    // Camera overlay
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Circle()
                                .fill(Color.black)
                                .frame(width: 36, height: 36)
                                .overlay(
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 16))
                                        .foregroundColor(.white)
                                )
                                .offset(x: -8, y: -8)
                        }
                    }
                }
                .frame(width: 120, height: 120)
            }
            
            Text("Tap to change photo")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
        }
    }
    
    private var basicInfoSection: some View {
        VStack(spacing: 20) {
            // Name Field
            VStack(alignment: .leading, spacing: 8) {
                Text("Display Name")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                TextField("Enter your display name", text: $displayName)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                            )
                    )
                    .foregroundColor(.black)
            }
            
            // Bio Field
            VStack(alignment: .leading, spacing: 8) {
                Text("Bio")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                        )
                        .frame(minHeight: 100)
                    
                    TextEditor(text: $bio)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.black)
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
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.black)
            
            ForEach(websiteLinks.indices, id: \.self) { index in
                HStack(spacing: 12) {
                    TextField("https://yourwebsite.com", text: $websiteLinks[index])
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.gray.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                                )
                        )
                        .foregroundColor(.black)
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
                            .foregroundColor(.black)
                        
                        Text("Add Website Link")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundColor(.black)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1.5)
                    )
                }
            }
        }
    }
    
    private var saveButton: some View {
        Button(action: saveProfile) {
            HStack {
                if isSaving {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                } else {
                    Text("Save Changes")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                }
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSaving || displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray.opacity(0.6) : Color.black)
            )
        }
        .disabled(isSaving || displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .padding(.top, 20)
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
                    self.error = error.localizedDescription
                } else {
                    dismiss()
                }
            }
        }
    }
}

#Preview {
    EditProfileView()
        .environmentObject(ProfileViewModel())
        .environmentObject(AuthViewModel())
} 