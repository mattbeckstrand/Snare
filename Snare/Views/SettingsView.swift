import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @AppStorage("colorSchemePreference") private var colorSchemePreference = "system"
    @State private var showingDeleteAccountAlert = false
    @State private var showingSignOutAlert = false
    
    // Admin check - check if user has admin role in profile
    private var isAdmin: Bool {
        let adminStatus = profileViewModel.user?.is_admin == true
        #if DEBUG
        print("🔍 Admin check - User: \(profileViewModel.user?.username ?? "unknown"), is_admin: \(profileViewModel.user?.is_admin ?? false), result: \(adminStatus)")
        #endif
        return adminStatus
    }

    private var displayTheme: String {
        switch colorSchemePreference {
        case "light": return "Light"
        case "dark": return "Dark"
        default: return "System"
        }
    }
    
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
                    
                    NavigationLink(destination: AccountManagementView()
                        .environmentObject(profileViewModel)) {
                        SettingsRow(
                            icon: "person.badge.key",
                            title: "Account Management",
                            subtitle: "Email & Password",
                            hasDisclosure: false
                        )
                    }
                } header: {
                    Text("Account").appTextStyle(.sectionTitle).textCase(nil)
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
                    
                    NavigationLink(destination: ListeningHistorySettingsView()
                        .environmentObject(authViewModel)) {
                        SettingsRow(
                            icon: "chart.line.uptrend.xyaxis",
                            title: "Listening History",
                            subtitle: "Sync settings, data preferences",
                            hasDisclosure: false
                        )
                    }
                } header: {
                    Text("Music & Content").appTextStyle(.sectionTitle).textCase(nil)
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
                    
                    /* App Preferences screen temporarily disabled */
                    HStack {
                        SettingsRow(
                            icon: "moon.circle",
                            title: "App Theme",
                            subtitle: displayTheme,
                            hasDisclosure: false
                        )
                        Picker("Theme", selection: $colorSchemePreference) {
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                            Text("System").tag("system")
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .frame(maxWidth: 180)
                    }
                    
                    // Discovery & Social settings removed
                } header: {
                    Text("Preferences").appTextStyle(.sectionTitle).textCase(nil)
                }

                // Privacy & Security Section
                Section {
                    NavigationLink(destination: PrivacySettingsView()
                        .environmentObject(profileViewModel)
                        .environmentObject(authViewModel)) {
                        SettingsRow(
                            icon: "lock.shield",
                            title: "Privacy & Security",
                            subtitle: "Account privacy, data export",
                            hasDisclosure: false
                        )
                    }
                    
                    NavigationLink(destination: ContentFilterSettingsView()) {
                        SettingsRow(
                            icon: "textformat.abc.dottedunderline",
                            title: "Content Filtering",
                            subtitle: "Test and learn about content filters",
                            hasDisclosure: false
                        )
                    }
                } header: {
                    Text("Privacy & Security").appTextStyle(.sectionTitle).textCase(nil)
                }

                // Development Section removed per requirements
                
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
                    
                    // Admin Dashboard (only show for admins)
                    if isAdmin {
                        NavigationLink(destination: AdminDashboardView()) {
                            SettingsRow(
                                icon: "shield.checkered",
                                title: "Admin Dashboard",
                                subtitle: "Content moderation and reports",
                                hasDisclosure: false
                            )
                        }
                    }
                } header: {
                    Text("Support & Legal").appTextStyle(.sectionTitle).textCase(nil)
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
                    Text("Account Actions").appTextStyle(.sectionTitle).textCase(nil)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .navigationBarItems(
                trailing: Button("Done") { dismiss() }
            )
            .onAppear {
                // Refresh profile to ensure admin status is up to date
                Task {
                    await profileViewModel.fetchUserProfile()
                }
            }
            
            #if DEBUG
            Section("Debug") {
                Button("Print Performance Summary") {
                    Task { @MainActor in
                        PerformanceTracker.shared.printSummary()
                    }
                }
                .foregroundColor(.blue)
                
                Button("Clear Profile Cache & Refresh") {
                    Task {
                        ProfileService.shared.invalidateCurrentUserProfileCache()
                        await profileViewModel.fetchUserProfile()
                    }
                }
                .foregroundColor(.orange)
                
                Button("Show Admin Status") {
                    print("🔍 Current admin status: \(isAdmin)")
                    print("🔍 User: \(profileViewModel.user?.username ?? "unknown")")
                    print("🔍 is_admin field: \(profileViewModel.user?.is_admin ?? false)")
                }
                .foregroundColor(.purple)
                
                Button("Test AdminService Check") {
                    Task {
                        let adminStatus = await AdminService.shared.checkCurrentUserAdminStatus()
                        print("🔍 AdminService check result: \(adminStatus)")
                    }
                }
                .foregroundColor(.green)
                
                Button("Make Current User Admin") {
                    Task {
                        guard let userId = AuthService.shared.session?.user.id.uuidString else {
                            print("🔍 No authenticated user found")
                            return
                        }
                        do {
                            try await AdminService.shared.makeUserAdmin(userId: userId)
                            print("🔍 Successfully made user admin")
                            // Refresh profile to get updated admin status
                            await profileViewModel.fetchUserProfile()
                        } catch {
                            print("🔍 Error making user admin: \(error)")
                        }
                    }
                }
                .foregroundColor(.red)
                
                Button("Check Database Schema") {
                    Task {
                        let schemaExists = await AdminService.shared.checkDatabaseSchema()
                        print("🔍 Database schema check result: \(schemaExists)")
                    }
                }
                .foregroundColor(.brown)
                
                Button("Check Report Tables") {
                    Task {
                        let tableResults = await AdminService.shared.checkReportTables()
                        print("🔍 Report tables check: \(tableResults)")
                    }
                }
                .foregroundColor(.cyan)
                
                Button("Test Admin Reports") {
                    Task {
                        do {
                            let reports = try await AdminService.shared.fetchReports()
                            print("🔍 Admin reports test successful: \(reports.totalCount) total reports")
                        } catch {
                            print("🔍 Admin reports test failed: \(error)")
                        }
                    }
                }
                .foregroundColor(.indigo)
            }
            #endif
        }
        // DeepLinkTestView sheet removed
        .alert("Sign Out", isPresented: $showingSignOutAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Sign Out", role: .destructive) {
                authViewModel.signOut()
                dismiss()
            }
        } message: {
            Text("Are you sure you want to sign out?")
        }
        .alert("Are you sure you want to delete your account?", isPresented: $showingDeleteAccountAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete Account", role: .destructive) {
                authViewModel.deleteAccount()
                dismiss()
            }
        } message: {
            Text("This action cannot be undone. All your Snare data will be permanently deleted.")
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(ProfileViewModel.shared)
        .environmentObject(AuthViewModel())
} 
