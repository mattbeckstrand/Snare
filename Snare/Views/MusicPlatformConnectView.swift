import SwiftUI
import Combine

struct MusicPlatformConnectView: View {
    @StateObject private var viewModel = MusicPlatformAuthViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var isSyncing = false
    @State private var syncResult: String?
    @State private var showError = false
    
    var body: some View {
        NavigationView {
            List {
                // Spotify Section
                Section {
                    HStack {
                        Image("spotify_icon") // Add this to your assets
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 30, height: 30)
                        
                        Text("Spotify")
                            .font(.headline)
                        
                        Spacer()
                        
                        if self.viewModel.isSpotifyAuthorized {
                            Button(action: {
                                self.viewModel.disconnectSpotify()
                            }) {
                                Text("Disconnect")
                                    .foregroundColor(.red)
                            }
                        } else {
                            Button(action: {
                                self.viewModel.connectSpotify()
                            }) {
                                Text("Connect")
                                    .foregroundColor(.green)
                            }
                        }
                    }
                    
                    if self.viewModel.isSpotifyAuthorized {
                        Button(action: { 
                            Task {
                                await syncSpotifyHistory()
                            }
                        }) {
                            HStack {
                                Text("Sync Spotify History")
                                if self.isSyncing {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(self.isSyncing)
                        
                        if let result = self.syncResult {
                            Text(result)
                                .foregroundColor(result.contains("Success") ? .green : .red)
                                .font(.footnote)
                        }
                    }
                } header: {
                    Text("Music Services")
                }
                
                // Apple Music Section
                Section {
                    HStack {
                        Image("apple_music_icon") // Add this to your assets
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 30, height: 30)
                        
                        Text("Apple Music")
                            .font(.headline)
                        
                        Spacer()
                        
                        if self.viewModel.isAppleMusicAuthorized {
                            Button(action: {
                                self.viewModel.disconnectAppleMusic()
                            }) {
                                Text("Disconnect")
                                    .foregroundColor(.red)
                            }
                        } else {
                            Button(action: {
                                self.viewModel.connectAppleMusic()
                            }) {
                                Text("Connect")
                                    .foregroundColor(.green)
                            }
                        }
                    }
                }
                
                if isSyncing {
                    Section {
                        HStack {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle())
                            Text("Syncing music history...")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                if let result = syncResult {
                    Section {
                        Text(result)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Connect Music Services")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        self.dismiss()
                    }
                }
            }
            .alert("Error", isPresented: $showError) {
                Button("OK") {
                    self.viewModel.error = nil
                    showError = false
                }
            } message: {
                if let error = self.viewModel.error {
                    Text(error)
                }
            }
            .onChange(of: viewModel.error) { error in
                showError = error != nil
            }
        }
    }
    
    private func syncSpotifyHistory() async {
        isSyncing = true
        syncResult = nil
        
        do {
            try await ListeningHistoryService.shared.syncSpotifyHistory()
            syncResult = "Success! Check your feed to see your listening history"
        } catch {
            syncResult = "Error: \(error.localizedDescription)"
        }
        
        isSyncing = false
    }
} 