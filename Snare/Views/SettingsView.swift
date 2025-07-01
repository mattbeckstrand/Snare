import SwiftUI
import PhotosUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showingDeleteAccountAlert = false
    @State private var showingSignOutAlert = false
    
    var body: some View {
        NavigationView {
            List {
                // Account Section
                Section {
                    NavigationLink(destination: EditProfileView()
                        .environmentObject(profileViewModel)
                        .environmentObject(authViewModel)) {
                        SettingsRow(
                            icon: "person.circle",
                            title: "Edit Profile",
                            subtitle: "Name, bio, photo"
                        )
                    }
                    
                    NavigationLink(destination: PrivacySettingsView()
                        .environmentObject(profileViewModel)) {
                        SettingsRow(
                            icon: "lock.shield",
                            title: "Privacy & Security",
                            subtitle: "Account privacy, blocked users"
                        )
                    }
                    
                    NavigationLink(destination: AccountManagementView()) {
                        SettingsRow(
                            icon: "person.badge.key",
                            title: "Account Management",
                            subtitle: "Email, password, verification"
                        )
                    }
                } header: {
                    Text("Account")
                }
                
                // Music & Content Section
                Section {
                    NavigationLink(destination: MusicPlatformSettingsView()
                        .environmentObject(profileViewModel)
                        .environmentObject(authViewModel)) {
                        SettingsRow(
                            icon: "music.note.list",
                            title: "Music Platforms",
                            subtitle: "Spotify, Apple Music connections"
                        )
                    }
                    
                    NavigationLink(destination: ListeningHistorySettingsView()) {
                        SettingsRow(
                            icon: "chart.line.uptrend.xyaxis",
                            title: "Listening History",
                            subtitle: "Sync settings, data preferences"
                        )
                    }
                    
                    NavigationLink(destination: DataManagementView()) {
                        SettingsRow(
                            icon: "internaldrive",
                            title: "Data Management",
                            subtitle: "Storage, downloads, cache"
                        )
                    }
                } header: {
                    Text("Music & Content")
                }
                
                // Preferences Section
                Section {
                    NavigationLink(destination: NotificationSettingsView()
                        .environmentObject(profileViewModel)) {
                        SettingsRow(
                            icon: "bell",
                            title: "Notifications",
                            subtitle: "Push notifications, email updates"
                        )
                    }
                    
                    NavigationLink(destination: AppPreferencesView()) {
                        SettingsRow(
                            icon: "slider.horizontal.3",
                            title: "App Preferences",
                            subtitle: "Theme, language, display"
                        )
                    }
                    
                    NavigationLink(destination: DiscoverySettingsView()) {
                        SettingsRow(
                            icon: "magnifyingglass.circle",
                            title: "Discovery & Social",
                            subtitle: "Recommendations, social features"
                        )
                    }
                } header: {
                    Text("Preferences")
                }
                
                // Support Section
                Section {
                    NavigationLink(destination: HelpSupportView()) {
                        SettingsRow(
                            icon: "questionmark.circle",
                            title: "Help & Support",
                            subtitle: "FAQ, contact us, feedback"
                        )
                    }
                    
                    NavigationLink(destination: AboutView()) {
                        SettingsRow(
                            icon: "info.circle",
                            title: "About",
                            subtitle: "Version info, terms, privacy"
                        )
                    }
                } header: {
                    Text("Support & Legal")
                }
                
                // Account Actions Section
                Section {
                    Button(action: { showingSignOutAlert = true }) {
                        SettingsRow(
                            icon: "rectangle.portrait.and.arrow.right",
                            title: "Sign Out",
                            titleColor: .primary
                        )
                    }
                    
                    Button(action: { showingDeleteAccountAlert = true }) {
                        SettingsRow(
                            icon: "trash",
                            title: "Delete Account",
                            titleColor: .red
                        )
                    }
                } header: {
                    Text("Account Actions")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .navigationBarItems(
                trailing: Button("Done") { dismiss() }
            )
        }
        .alert("Sign Out", isPresented: $showingSignOutAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Sign Out", role: .destructive) {
                authViewModel.signOut()
                dismiss()
            }
        } message: {
            Text("Are you sure you want to sign out?")
        }
        .alert("Delete Account", isPresented: $showingDeleteAccountAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                // TODO: Implement account deletion
                print("Delete account requested")
            }
        } message: {
            Text("This action cannot be undone. All your data will be permanently deleted.")
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(ProfileViewModel.shared)
        .environmentObject(AuthViewModel())
} 
