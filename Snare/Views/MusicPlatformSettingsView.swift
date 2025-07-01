import SwiftUI

struct MusicPlatformSettingsView: View {
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showingMusicPlatformConnect = false
    @State private var newConnectionAdded = false
    @State private var autoSyncEnabled = true
    @State private var syncFrequency = "Daily"
    @State private var includePrivateListening = false
    
    let syncFrequencyOptions = ["Real-time", "Hourly", "Daily", "Weekly", "Manual"]
    
    var body: some View {
        List {
            // Connected Platforms Section
            Section {
                if profileViewModel.platformConnections.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No music platforms connected")
                            .foregroundColor(.secondary)
                        Text("Connect your Spotify or Apple Music account to sync your listening history and get personalized recommendations.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                } else {
                    ForEach(profileViewModel.platformConnections) { connection in
                        PlatformConnectionRow(connection: connection)
                    }
                }
                
                Button("Add Music Platform") {
                    showingMusicPlatformConnect = true
                }
                .foregroundColor(.blue)
            } header: {
                Text("Connected Platforms")
            }
            
            // Sync Settings Section
            Section {
                Toggle("Auto Sync", isOn: $autoSyncEnabled)
                
                if autoSyncEnabled {
                    HStack {
                        Text("Sync Frequency")
                        Spacer()
                        Picker("Sync Frequency", selection: $syncFrequency) {
                            ForEach(syncFrequencyOptions, id: \.self) { option in
                                Text(option).tag(option)
                            }
                        }
                        .pickerStyle(MenuPickerStyle())
                    }
                }
                
                Toggle("Include Private Listening", isOn: $includePrivateListening)
                
                Button("Sync Now") {
                    Task {
                        await ListeningHistoryService.shared.syncAllPlatforms()
                    }
                }
                .foregroundColor(.blue)
            } header: {
                Text("Sync Settings")
            } footer: {
                Text("Auto sync will automatically update your listening history. Private listening sessions will be excluded unless enabled above.")
            }
            
            // Data Management Section
            Section {
                HStack {
                    Text("Total Songs Synced")
                    Spacer()
                    Text("1,247") // TODO: Get actual count
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Last Sync")
                    Spacer()
                    Text("2 hours ago") // TODO: Get actual last sync time
                        .foregroundColor(.secondary)
                }
                
                Button("Clear Listening History") {
                    // TODO: Implement clear history
                }
                .foregroundColor(.red)
            } header: {
                Text("Data")
            }
            
            // Platform Permissions Section
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Spotify Permissions")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Text("• Read your recently played tracks\n• Read your top artists and tracks\n• Read your saved tracks and albums")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Apple Music Permissions")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Text("• Access your music library\n• Read your listening history\n• View your playlists")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("Platform Permissions")
            } footer: {
                Text("These permissions are required to sync your music data. You can revoke access at any time by disconnecting the platform.")
            }
        }
        .navigationTitle("Music Platforms")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showingMusicPlatformConnect, onDismiss: {
            if newConnectionAdded {
                Task {
                    await profileViewModel.fetchPlatformConnections()
                    newConnectionAdded = false
                }
            }
        }) {
            MusicPlatformConnectView(context: .profile, onConnection: {
                newConnectionAdded = true
            })
            .environmentObject(authViewModel)
            .environmentObject(MusicPlatformAuthViewModel.shared)
        }
        .onAppear {
            Task {
                await profileViewModel.fetchPlatformConnections()
            }
        }
        .environmentObject(ProfileViewModel.shared)
    }
}

struct PlatformConnectionRow: View {
    let connection: PlatformConnection
    @State private var showingDisconnectAlert = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Platform icon
            Image(systemName: platformIcon)
                .font(.system(size: 24))
                .foregroundColor(platformColor)
                .frame(width: 32, height: 32)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(platformName)
                    .font(.system(size: 16, weight: .medium))
                
                Text(connection.isActive ? "Connected" : "Disconnected")
                    .font(.system(size: 14))
                    .foregroundColor(connection.isActive ? .green : .red)
            }
            
            Spacer()
            
            Button("Disconnect") {
                showingDisconnectAlert = true
            }
            .font(.system(size: 14))
            .foregroundColor(.red)
        }
        .padding(.vertical, 4)
        .alert("Disconnect \(platformName)?", isPresented: $showingDisconnectAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Disconnect", role: .destructive) {
                Task {
                    // TODO: Implement disconnect functionality
                    await disconnectPlatform()
                }
            }
        } message: {
            Text("This will stop syncing your \(platformName) listening history. You can reconnect at any time.")
        }
    }
    
    private var platformName: String {
        // TODO: Map platform ID to name
        return "Spotify" // Placeholder
    }
    
    private var platformIcon: String {
        // TODO: Map platform ID to icon
        return "music.note"
    }
    
    private var platformColor: Color {
        // TODO: Map platform ID to color
        return .green
    }
    
    private func disconnectPlatform() async {
        // TODO: Implement platform disconnection
        print("Disconnecting platform: \(connection.platformId)")
    }
}

#Preview {
    NavigationView {
        MusicPlatformSettingsView()
            .environmentObject(AuthViewModel())
    }
} 