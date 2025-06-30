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
                    
                    NavigationLink(destination: PrivacySettingsView()) {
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
                    NavigationLink(destination: NotificationSettingsView()) {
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

struct SettingsRow: View {
    let icon: String
    let title: String
    let subtitle: String?
    let titleColor: Color
    let hasDisclosure: Bool
    
    init(icon: String, title: String, subtitle: String? = nil, titleColor: Color = .primary, hasDisclosure: Bool = true) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.titleColor = titleColor
        self.hasDisclosure = hasDisclosure
    }
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(.blue)
                .frame(width: 28, height: 28)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(titleColor)
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            if hasDisclosure {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SettingsView()
        .environmentObject(ProfileViewModel())
        .environmentObject(AuthViewModel())
} 