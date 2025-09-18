import SwiftUI

// MARK: - Account Management
struct AccountManagementView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var profileViewModel: ProfileViewModel
    
    @State private var isPrivateAccount = false
    @State private var hasLoaded = false
    @State private var isSaving = false
    @State private var error: String?
    
    var body: some View {
        List {
            // Read-only account identifiers
            Section {
                NavigationLink(destination: ChangeUsernameView()
                    .environmentObject(profileViewModel)
                    .environmentObject(authViewModel)) {
                    SettingsRow(
                        icon: "person.fill",
                        title: "Username",
                        subtitle: profileViewModel.user?.username ?? "Unknown",
                        hasDisclosure: true
                    )
                }
                SettingsRow(
                    icon: "envelope.fill",
                    title: "Email",
                    subtitle: AuthService.shared.session?.user.email ?? "Unknown",
                    hasDisclosure: false
                )
            }

            // Privacy toggle
            Section {
                Toggle("Private Account", isOn: $isPrivateAccount)
                    .onChange(of: isPrivateAccount) { _ in
                        if hasLoaded { savePrivacy() }
                    }
            }

            // Security actions
            Section {
                NavigationLink(destination: ChangePasswordView()) {
                    SettingsRow(
                        icon: "key.fill",
                        title: "Change Password",
                        subtitle: nil,
                        hasDisclosure: false
                    )
                }
            }
            /* Example template
            Section("Account Activity") {
                NavigationLink(destination: LoginActivityView()) {
                    Text("Login Activity")
                }
            }
            */
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.large)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .onAppear {
            if let privacy = profileViewModel.user?.privacy_settings {
                isPrivateAccount = privacy.is_private_account ?? false
            }
            hasLoaded = true
        }
        .alert("Error", isPresented: Binding<Bool>(get: { error != nil }, set: { _ in error = nil })) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(error ?? "")
        }
    }

    private func savePrivacy() {
        isSaving = true
        let privacy = PrivacySettings(is_private_account: isPrivateAccount)
        Task {
            await profileViewModel.updatePrivacySettings(privacy)
            await MainActor.run {
                isSaving = false
                if let err = profileViewModel.error {
                    self.error = err
                }
            }
        }
    }
} 