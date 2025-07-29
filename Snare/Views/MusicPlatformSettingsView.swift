import SwiftUI

struct MusicPlatformSettingsView: View {
    @EnvironmentObject var profileViewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showingMusicPlatformConnect = false
    @State private var newConnectionAdded = false
    @AppStorage("includePrivateListening") private var includePrivateListening = false
    @ObservedObject private var listeningHistoryService = ListeningHistoryService.shared
    
    var body: some View {
        List {
            // Connected Platforms Section
            Section {
                if profileViewModel.platformConnections.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No music platforms connected")
                            .foregroundColor(.secondary)
                        Text("Connect your Spotify or Apple Music account to sync your listening history and get personalized recommendations.")
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                } else {
                    ForEach(profileViewModel.platformConnections) { connection in
                        PlatformConnectionRow(connection: connection)
                    }
                }
                
                Button {
                    showingMusicPlatformConnect = true
                } label: {
                    SettingsRow(
                        icon: "plus.circle",
                        title: "Add Music Platform",
                        subtitle: nil,
                        titleColor: AppColors.accent,
                        hasDisclosure: false
                    )
                }
            } header: {
                Text("Connected Platforms").appTextStyle(.sectionTitle).textCase(nil)
            }
            
            // Sync Settings Section – auto sync is always on
            Section {
                HStack {
                    Text("Auto Sync")
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                }
                .accessibilityLabel("Auto Sync is On")

                Toggle("Include Private Listening", isOn: $includePrivateListening)

                Button("Sync Now") {
                    Task {
                        await ListeningHistoryService.shared.syncAllPlatforms()
                    }
                }
                .foregroundColor(.blue)
            } header: {
                Text("Sync Settings").appTextStyle(.sectionTitle).textCase(nil)
            } footer: {
                Text("Your listening history will be synced automatically in the background. Private listening sessions will be excluded unless enabled above.")
            }
            
            // Data Management Section
            Section {
                HStack {
                    Text("Total Songs Synced")
                    Spacer()
                    Text("\(listeningHistoryService.totalSongsSynced)")
                        .foregroundColor(.secondary)
                }
                
                HStack {
                    Text("Last Sync")
                    Spacer()
                    Text(lastSyncDisplay)
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("Data").appTextStyle(.sectionTitle).textCase(nil)
            }
            
            // Platform Permissions Section
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Spotify Permissions")
                        .appTextStyle(.headline)
                        .fontWeight(.medium)
                    Text("• Read your recently played tracks\n• Read your top artists and tracks\n• Read your saved tracks and albums")
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Apple Music Permissions")
                        .appTextStyle(.headline)
                        .fontWeight(.medium)
                    Text("• Access your music library\n• Read your listening history\n• View your playlists")
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                }
            } header: {
                Text("Platform Permissions").appTextStyle(.sectionTitle).textCase(nil)
            } footer: {
                Text("These permissions are required to sync your music data. You can revoke access at any time by disconnecting the platform.")
            }
        }
        .navigationTitle("Music Platforms")
        .navigationBarTitleDisplayMode(.large)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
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
    
    private var lastSyncDisplay: String {
        if let date = listeningHistoryService.lastSyncDate {
            return date.timeAgoDisplay()
        } else {
            return "Never"
        }
    }
}

struct PlatformConnectionRow: View {
    let connection: PlatformConnection
    @State private var showingDisconnectAlert = false
    @EnvironmentObject var profileViewModel: ProfileViewModel
    
    private var connectionStatusText: String {
        if !connection.isActive {
            return "Disconnected"
        }
        
        switch connection.status {
        case "waitlisted":
            return "Waitlisted (Limited Access)"
        case "active":
            return "Connected"
        default:
            return "Connected"
        }
    }
    
    private var connectionStatusColor: Color {
        if !connection.isActive {
            return .red
        }
        
        switch connection.status {
        case "waitlisted":
            return .orange
        case "active":
            return .green
        default:
            return .green
        }
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Platform icon
            Image(systemName: platformIcon)
                .appTextStyle(.title)
                .appForeground(platformColor)
                .frame(width: 32, height: 32)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(platformName)
                    .appTextStyle(.body)
                
                Text(connectionStatusText)
                    .appTextStyle(.secondary)
                    .appForeground(connectionStatusColor)
            }
            
            Spacer()
            
            if connection.status == "waitlisted" {
                Button("Info") {
                    // Show waitlist info
                }
                .appTextStyle(.secondary)
                .appForeground(.blue)
            } else {
                Button("Disconnect") {
                    showingDisconnectAlert = true
                }
                .appTextStyle(.secondary)
                .appForeground(.red)
            }
        }
        .padding(.vertical, 4)
        .alert("Disconnect \(platformName)?", isPresented: $showingDisconnectAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Disconnect", role: .destructive) {
                Task {
                    // TODO: Implement disconnect functionality
                    await profileViewModel.disconnectPlatform(apiIdentifier: apiIdentifier)
                }
            }
        } message: {
            Text("This will stop syncing your \(platformName) listening history. You can reconnect at any time.")
        }
    }
    
    // Derive platform display properties from connection data
    private var apiIdentifier: String {
        connection.platform?.apiIdentifier.lowercased() ?? ""
    }

    private var platformName: String {
        connection.platform?.name ?? "Unknown Platform"
    }

    private var platformIcon: String {
        switch apiIdentifier {
        case "spotify":
            return "music.note"
        case "apple_music":
            return "applelogo"
        default:
            return "music.note"
        }
    }

    private var platformColor: Color {
        switch apiIdentifier {
        case "spotify":
            return Color.green
        case "apple_music":
            return Color.red
        default:
            return Color.blue
        }
    }
}

#Preview {
    NavigationView {
        MusicPlatformSettingsView()
            .environmentObject(AuthViewModel())
    }
} 