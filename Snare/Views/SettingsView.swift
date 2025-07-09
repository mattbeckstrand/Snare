import SwiftUI
import PhotosUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showingDeleteAccountAlert = false
    @State private var showingSignOutAlert = false
    @State private var showingDeepLinkTest = false
    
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
                            subtitle: "Name, bio, photo",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: PrivacySettingsView()
                        .environmentObject(profileViewModel)) {
                        SettingsRow(
                            icon: "lock.shield",
                            title: "Privacy & Security",
                            subtitle: "Account privacy, blocked users",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: AccountManagementView()) {
                        SettingsRow(
                            icon: "person.badge.key",
                            title: "Account Management",
                            subtitle: "Email, password, verification",
                            hasDisclosure: false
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
                            subtitle: "Spotify, Apple Music connections",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: ListeningHistorySettingsView()) {
                        SettingsRow(
                            icon: "chart.line.uptrend.xyaxis",
                            title: "Listening History",
                            subtitle: "Sync settings, data preferences",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: DataManagementView()) {
                        SettingsRow(
                            icon: "internaldrive",
                            title: "Data Management",
                            subtitle: "Storage, downloads, cache",
                            hasDisclosure: false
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
                            subtitle: "Push notifications, email updates",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: AppPreferencesView()) {
                        SettingsRow(
                            icon: "slider.horizontal.3",
                            title: "App Preferences",
                            subtitle: "Theme, language, display",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: DiscoverySettingsView()) {
                        SettingsRow(
                            icon: "magnifyingglass.circle",
                            title: "Discovery & Social",
                            subtitle: "Recommendations, social features",
                            hasDisclosure: false
                        )
                    }
                } header: {
                    Text("Preferences")
                }
                
                // Development Section (for testing)
                #if DEBUG
                Section {
                    Button(action: { showingDeepLinkTest = true }) {
                        SettingsRow(
                            icon: "link",
                            title: "Deep Link Testing",
                            subtitle: "Test notification deep links",
                            hasDisclosure: false
                        )
                    }
                } header: {
                    Text("Development")
                }
                #endif
                
                // Support Section
                Section {
                    NavigationLink(destination: HelpSupportView()) {
                        SettingsRow(
                            icon: "questionmark.circle",
                            title: "Help & Support",
                            subtitle: "FAQ, contact us, feedback",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: AboutView()) {
                        SettingsRow(
                            icon: "info.circle",
                            title: "About",
                            subtitle: "Version info, terms, privacy",
                            hasDisclosure: false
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
                            titleColor: .primary,
                            hasDisclosure: false
                        )
                    }
                    
                    Button(action: { showingDeleteAccountAlert = true }) {
                        SettingsRow(
                            icon: "trash",
                            title: "Delete Account",
                            titleColor: .red,
                            hasDisclosure: false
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
        .sheet(isPresented: $showingDeepLinkTest) {
            DeepLinkTestView()
                .environmentObject(DeepLinkService.shared)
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
