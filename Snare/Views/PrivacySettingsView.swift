import SwiftUI

struct PrivacySettingsView: View {
    @State private var isPrivateAccount = false
    @State private var showListeningActivity = true
    @State private var allowMessagesFromEveryone = false
    @State private var showInDiscovery = true
    @State private var shareListeningStats = true
    @State private var allowFollowRequests = true
    
    var body: some View {
        List {
            // Account Privacy Section
            Section {
                Toggle("Private Account", isOn: $isPrivateAccount)
                
                if !isPrivateAccount {
                    Toggle("Show in Discovery", isOn: $showInDiscovery)
                }
                
                Toggle("Allow Follow Requests", isOn: $allowFollowRequests)
            } header: {
                Text("Account Privacy")
            } footer: {
                Text(isPrivateAccount ? "When your account is private, only followers can see your activity and music." : "Your profile and activity are visible to all users.")
            }
            
            // Activity Visibility Section
            Section {
                Toggle("Show Listening Activity", isOn: $showListeningActivity)
                Toggle("Share Listening Stats", isOn: $shareListeningStats)
                
                HStack {
                    Text("Who can see your favorites")
                    Spacer()
                    Text("Everyone")
                        .foregroundColor(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    // TODO: Navigate to favorites visibility settings
                }
            } header: {
                Text("Activity Visibility")
            } footer: {
                Text("Control what information about your music listening is visible to other users.")
            }
            
            // Messages & Communication Section
            Section {
                Toggle("Allow Messages from Everyone", isOn: $allowMessagesFromEveryone)
                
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
                        Text("3") // TODO: Get actual count
                            .foregroundColor(.secondary)
                    }
                }
                
                NavigationLink(destination: MutedUsersView()) {
                    HStack {
                        Text("Muted Users")
                        Spacer()
                        Text("1") // TODO: Get actual count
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
                // TODO: Implement data download request
            }
            .buttonStyle(.borderedProminent)
            
            Spacer()
        }
        .padding()
        .navigationTitle("Download Data")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DataDeletionView: View {
    @State private var showingDeletionAlert = false
    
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
            
            Spacer()
        }
        .padding()
        .navigationTitle("Delete Data")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete All Data?", isPresented: $showingDeletionAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                // TODO: Implement data deletion request
            }
        } message: {
            Text("This will permanently delete your account and all data. This action cannot be undone.")
        }
    }
}

#Preview {
    NavigationView {
        PrivacySettingsView()
    }
} 