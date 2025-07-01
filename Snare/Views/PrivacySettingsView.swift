import SwiftUI

struct PrivacySettingsView: View {
    @EnvironmentObject var profileViewModel: ProfileViewModel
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
                    .onChange(of: isPrivateAccount) { newValue in
                        if hasLoaded {
                            savePrivacySettings()
                        }
                    }
                
                if !isPrivateAccount {
                    Toggle("Show in Discovery", isOn: $showInDiscovery)
                        .onChange(of: showInDiscovery) { newValue in
                            if hasLoaded {
                                savePrivacySettings()
                            }
                        }
                }
                
                Toggle("Allow Follow Requests", isOn: $allowFollowRequests)
                    .onChange(of: allowFollowRequests) { newValue in
                        if hasLoaded {
                            savePrivacySettings()
                        }
                    }
            } header: {
                Text("Account Privacy")
            } footer: {
                Text(isPrivateAccount ? "When your account is private, only followers can see your activity and music." : "Your profile and activity are visible to all users.")
            }
            
            // Activity Visibility Section
            Section {
                Toggle("Show Listening Activity", isOn: $showListeningActivity)
                    .onChange(of: showListeningActivity) { newValue in
                        if hasLoaded {
                            savePrivacySettings()
                        }
                    }
                
                Toggle("Share Listening Stats", isOn: $shareListeningStats)
                    .onChange(of: shareListeningStats) { newValue in
                        if hasLoaded {
                            savePrivacySettings()
                        }
                    }
                
                Toggle("Show Statistics", isOn: $showStats)
                    .onChange(of: showStats) { newValue in
                        if hasLoaded {
                            savePrivacySettings()
                        }
                    }
                
                Toggle("Show Favorites", isOn: $showFavorites)
                    .onChange(of: showFavorites) { newValue in
                        if hasLoaded {
                            savePrivacySettings()
                        }
                    }
            } header: {
                Text("Activity Visibility")
            } footer: {
                Text("Control what information about your music listening is visible to other users.")
            }
            
            // Messages & Communication Section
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
                    // TODO: Navigate to message filtering settings
                }
            } header: {
                Text("Messages & Communication")
            } footer: {
                Text(allowMessagesFromEveryone ? "Anyone can send you messages." : "Only people you follow can send you messages.")
            }
            
            // Blocked Users Section
            Section {
                NavigationLink(destination: BlockedUsersView()) {
                    HStack {
                        Text("Blocked Users")
                        Spacer()
                        Text("0") // TODO: Get actual count from database
                            .foregroundColor(.secondary)
                    }
                }
                
                NavigationLink(destination: MutedUsersView()) {
                    HStack {
                        Text("Muted Users")
                        Spacer()
                        Text("0") // TODO: Get actual count from database
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("Blocked & Muted")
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
            show_stats: showStats,
            show_favorites: showFavorites,
            show_listening_activity: showListeningActivity,
            is_private_account: isPrivateAccount,
            show_in_discovery: showInDiscovery,
            allow_follow_requests: allowFollowRequests,
            allow_messages_from_everyone: allowMessagesFromEveryone,
            share_listening_stats: shareListeningStats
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

// Placeholder views for blocked/muted users
struct BlockedUsersView: View {
    var body: some View {
        List {
            Text("No blocked users")
                .foregroundColor(.secondary)
        }
        .navigationTitle("Blocked Users")
        .navigationBarTitleDisplayMode(.large)
    }
}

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
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 50))
                .foregroundColor(.blue)
            
            Text("Download Your Data")
                .font(.title2)
                .fontWeight(.bold)
            
            Text("We'll create a file with your Snare data including your profile, listening history, favorites, and more.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal)
            
            Button("Request Data Download") {
                requestDataDownload()
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRequestingDownload)
            
            if isRequestingDownload {
                ProgressView()
                    .padding(.top)
            }
            
            Spacer()
        }
        .padding()
        .navigationTitle("Download Data")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Data Download", isPresented: $showingAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
    }
    
    private func requestDataDownload() {
        isRequestingDownload = true
        
        // TODO: Implement actual data download request to backend
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            isRequestingDownload = false
            alertMessage = "Your data download request has been submitted. You'll receive an email when it's ready."
            showingAlert = true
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
                .font(.system(size: 50))
                .foregroundColor(.red)
            
            Text("Delete Your Data")
                .font(.title2)
                .fontWeight(.bold)
            
            Text("This will permanently delete your account and all associated data. This action cannot be undone.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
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
        
        // TODO: Implement actual data deletion request to backend
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            isDeletingData = false
            alertMessage = "Your data deletion request has been submitted. You'll receive a confirmation email within 24 hours."
            showingResult = true
        }
    }
}

#Preview {
    NavigationView {
        PrivacySettingsView()
            .environmentObject(ProfileViewModel.shared)
    }
} 