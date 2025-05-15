import SwiftUI
import PhotosUI

struct ProfileEditView: View {
    @State private var profileImage: UIImage? = nil
    @State private var bio: String = ""
    @State private var websiteLinks: [String] = [""]
    @State private var showingImagePicker = false
    @State private var selectedPhoto: PhotosPickerItem? = nil
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var profileViewModel: ProfileViewModel
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Profile Image")) {
                    Button(action: { showingImagePicker = true }) {
                        if let image = profileImage {
                            Image(uiImage: image)
                                .resizable()
                                .frame(width: 100, height: 100)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: "person.crop.circle")
                                .resizable()
                                .frame(width: 100, height: 100)
                                .foregroundColor(.gray)
                        }
                    }
                    .photosPicker(isPresented: $showingImagePicker, selection: $selectedPhoto, matching: .images)
                    .onChange(of: selectedPhoto) { newItem in
                        if let newItem {
                            Task {
                                if let data = try? await newItem.loadTransferable(type: Data.self), let uiImage = UIImage(data: data) {
                                    profileImage = uiImage
                                }
                            }
                        }
                    }
                }
                Section(header: Text("Bio")) {
                    TextEditor(text: $bio)
                        .frame(height: 100)
                }
                Section(header: Text("Website Links")) {
                    ForEach(websiteLinks.indices, id: \ .self) { idx in
                        HStack {
                            TextField("https://yourwebsite.com", text: $websiteLinks[idx])
                            if websiteLinks.count > 1 {
                                Button(action: { websiteLinks.remove(at: idx) }) {
                                    Image(systemName: "minus.circle.fill").foregroundColor(.red)
                                }
                            }
                        }
                    }
                    Button(action: { websiteLinks.append("") }) {
                        HStack {
                            Image(systemName: "plus.circle")
                            Text("Add Link")
                        }
                    }
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button("Cancel", action: { dismiss() }),
                trailing: Button("Save", action: {
                    Task {
                        await profileViewModel.saveProfile(profileImage: profileImage, bio: bio, websiteLinks: websiteLinks)
                        dismiss()
                    }
                })
            )
        }
    }
}

#Preview {
    ProfileEditView().environmentObject(ProfileViewModel())
} 