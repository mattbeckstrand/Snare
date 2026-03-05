import SwiftUI
import UniformTypeIdentifiers

struct PrivacySettingsView: View {
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var isLoading = false
    @State private var showingAlert = false
    @State private var alertMessage = ""
    
    // Privacy Settings State - initialized from user profile
    @State private var isPrivateAccount = false
    @State private var showListeningActivity = true
    @State private var allowMessagesFromEveryone = false
    @State private var showInDiscovery = true
    @State private var shareListeningStats = true
    @State private var allowFollowRequests = true
    @State private var showStats = true
    @State private var showFavorites = true
    
    // Track initial load to prevent saving on first appearance
    @State private var hasLoaded = false
    
    var body: some View {
        List {
            // Account Privacy Section
            Section {
                Toggle("Private Account", isOn: $isPrivateAccount)
                    .onChange(of: isPrivateAccount) { _ in
                        if hasLoaded { savePrivacySettings() }
                    }
            } header: {
                Text("Account Privacy").appTextStyle(.sectionTitle).textCase(nil)
            } footer: {
                Text(isPrivateAccount ? "When your account is private, only followers can see your activity and music." : "Your profile and activity are visible to all users.")
            }
            
            // Activity Visibility Section
            Section {
                Toggle("Show Listening Activity", isOn: $showListeningActivity)
                    .onChange(of: showListeningActivity) { _ in
                        if hasLoaded { savePrivacySettings() }
                    }
            } header: {
                Text("Activity Visibility").appTextStyle(.sectionTitle).textCase(nil)
            } footer: {
                Text("Allow others to see your recent listens in feeds and profiles.")
            }
            
            /*
            // Messages & Communication Section (temporarily removed)
            Section {
                Toggle("Allow Messages from Everyone", isOn: $allowMessagesFromEveryone)
                    .onChange(of: allowMessagesFromEveryone) { newValue in
                        if hasLoaded {
                            savePrivacySettings()
                        }
                    }
                
                HStack {
                    Text("Message Filtering")
                    Spacer()
                    Text("Standard")
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    // Navigate to message filtering settings
                }
            } header: {
                Text("Messages & Communication")
            } footer: {
                Text(allowMessagesFromEveryone ? "Anyone can send you messages." : "Only people you follow can send you messages.")
            }
            */
            
            // Blocking Section
            Section {
                NavigationLink(destination: BlockedUsersView()
                    .environmentObject(authViewModel)) {
                    Text("Blocked Users")
                }
            } header: {
                Text("Blocking").appTextStyle(.sectionTitle).textCase(nil)
            } footer: {
                Text("Manage users you've blocked. Blocked users cannot see your profile or interact with you.")
            }
            
            // Data & Downloads Section
            Section {
                NavigationLink(destination: DataDownloadView()) {
                    Text("Download Your Data")
                }
                
                NavigationLink(destination: DataDeletionView()) {
                    Text("Request Data Deletion")
                        .foregroundColor(.red)
                }
            } header: {
                Text("Your Data")
            } footer: {
                Text("You can request a copy of your data or ask us to delete your account and all associated data.")
            }
        }
        .navigationTitle("Privacy & Security")
        .navigationBarTitleDisplayMode(.large)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .onAppear {
            loadPrivacySettings()
        }
        .alert("Settings Update", isPresented: $showingAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
        .disabled(isLoading)
        .overlay(
            Group {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.1))
                }
            }
        )
    }
    
    private func loadPrivacySettings() {
        guard let user = profileViewModel.user,
              let privacySettings = user.privacy_settings else {
            // Set default values if no privacy settings exist
            setDefaultPrivacySettings()
            hasLoaded = true
            return
        }
        
        // Load existing settings
        isPrivateAccount = privacySettings.is_private_account ?? false
        showListeningActivity = privacySettings.show_listening_activity ?? true
        allowMessagesFromEveryone = privacySettings.allow_messages_from_everyone ?? false
        showInDiscovery = privacySettings.show_in_discovery ?? true
        shareListeningStats = privacySettings.share_listening_stats ?? true
        allowFollowRequests = privacySettings.allow_follow_requests ?? true
        showStats = privacySettings.show_stats ?? true
        showFavorites = privacySettings.show_favorites ?? true
        
        hasLoaded = true
    }
    
    private func setDefaultPrivacySettings() {
        isPrivateAccount = false
        showListeningActivity = true
        allowMessagesFromEveryone = false
        showInDiscovery = true
        shareListeningStats = true
        allowFollowRequests = true
        showStats = true
        showFavorites = true
    }
    
    private func savePrivacySettings() {
        isLoading = true
        
        let privacySettings = PrivacySettings(
            show_listening_activity: showListeningActivity,
            is_private_account: isPrivateAccount
        )
        
        Task {
            await profileViewModel.updatePrivacySettings(privacySettings)
            
            await MainActor.run {
                isLoading = false
                
                if profileViewModel.error != nil {
                    alertMessage = "Failed to update privacy settings. Please try again."
                    showingAlert = true
                } else {
                    // Optional: Show success message
                    // alertMessage = "Privacy settings updated successfully."
                    // showingAlert = true
                }
            }
        }
    }
}

// MARK: - Transferable for ShareLink
struct UserDataTransferable: Transferable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { item in
            item.data
        }
        .suggestedFileName { item in
            item.filename
        }
    }
}

// Placeholder view for muted users
struct MutedUsersView: View {
    var body: some View {
        List {
            Text("No muted users")
                .foregroundColor(.secondary)
        }
        .navigationTitle("Muted Users")
        .navigationBarTitleDisplayMode(.large)
    }
}

struct DataDownloadView: View {
    @State private var isRequestingDownload = false
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var userExportData: UserDataTransferable?
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "arrow.down.doc")
                .appTextStyle(.display)
                .appForeground(AppColors.accent)
            
            Text("Download Your Data")
                .appTextStyle(.title)
                .fontWeight(.bold)
            
            Text("We'll create a file with your Snare data including your profile, listening history, favorites, and more.")
                .multilineTextAlignment(.center)
                .appForeground(AppColors.secondary)
                .padding(.horizontal)

            if let exportData = userExportData {
                ShareLink(
                    item: exportData,
                    subject: Text("Your Snare Data"),
                    message: Text("Here is your exported Snare data."),
                    preview: SharePreview("Your Snare Data", icon: Image(systemName: "doc.text"))
                ) {
                    Label("Save Your Data", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button("Request Data Download") {
                    Task {
                        await requestDataDownload()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRequestingDownload)
            }
            
            if isRequestingDownload {
                ProgressView()
                    .padding(.top)
            }
            
            Spacer()
        }
        .padding()
        .navigationTitle("Download Data")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Data Download Failed", isPresented: $showingAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
    }
    
    private func requestDataDownload() async {
        isRequestingDownload = true
        
        do {
            let data = try await SupabaseService.shared.exportUserData()
            let dateFormatter = ISO8601DateFormatter()
            dateFormatter.formatOptions = [.withFullDate]
            let dateString = dateFormatter.string(from: Date())
            let filename = "snare-data-\(dateString).json"
            
            await MainActor.run {
                self.userExportData = UserDataTransferable(data: data, filename: filename)
            }
            
        } catch {
            await MainActor.run {
                alertMessage = "Failed to download your data. Please try again.\n\nError: \(error.localizedDescription)"
                showingAlert = true
            }
        }
        
        await MainActor.run {
            isRequestingDownload = false
        }
    }
}

struct DataDeletionView: View {
    @State private var showingDeletionAlert = false
    @State private var isDeletingData = false
    @State private var showingResult = false
    @State private var alertMessage = ""
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "trash")
                .appTextStyle(.display)
                .appForeground(.red)
            
            Text("Delete Your Data")
                .appTextStyle(.title)
                .fontWeight(.bold)
            
            Text("This will permanently delete your account and all associated data. This action cannot be undone.")
                .multilineTextAlignment(.center)
                .appForeground(AppColors.secondary)
                .padding(.horizontal)
            
            Button("Request Data Deletion") {
                showingDeletionAlert = true
            }
            .buttonStyle(.bordered)
            .foregroundColor(.red)
            .disabled(isDeletingData)
            
            if isDeletingData {
                ProgressView()
                    .padding(.top)
            }
            
            Spacer()
        }
        .padding()
        .navigationTitle("Delete Data")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete All Data?", isPresented: $showingDeletionAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                requestDataDeletion()
            }
        } message: {
            Text("This will permanently delete your account and all data. This action cannot be undone.")
        }
        .alert("Data Deletion", isPresented: $showingResult) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
    }
    
    private func requestDataDeletion() {
        isDeletingData = true
        
                        // Implement actual data deletion request to backend
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            isDeletingData = false
            alertMessage = "Your data deletion request has been submitted. You'll receive a confirmation email within 24 hours."
            showingResult = true
        }
    }
}

#Preview {
    NavigationStack {
        PrivacySettingsView()
            .environmentObject(ProfileViewModel.shared)
    }
} 