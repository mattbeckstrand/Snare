import SwiftUI

struct MusicPlatformConnectView: View {
    @StateObject private var viewModel = MusicPlatformAuthViewModel()
    @Environment(\.dismiss) private var dismiss
    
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
                        
                        if viewModel.isSpotifyAuthorized {
                            Button(action: {
                                viewModel.disconnectSpotify()
                            }) {
                                Text("Disconnect")
                                    .foregroundColor(.red)
                            }
                        } else {
                            Button(action: {
                                viewModel.connectSpotify()
                            }) {
                                Text("Connect")
                                    .foregroundColor(.green)
                            }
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
                        
                        if viewModel.isAppleMusicAuthorized {
                            Button(action: {
                                viewModel.disconnectAppleMusic()
                            }) {
                                Text("Disconnect")
                                    .foregroundColor(.red)
                            }
                        } else {
                            Button(action: {
                                viewModel.connectAppleMusic()
                            }) {
                                Text("Connect")
                                    .foregroundColor(.green)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Connect Music")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .alert("Error", isPresented: .constant(viewModel.error != nil)) {
                Button("OK") {
                    viewModel.error = nil
                }
            } message: {
                if let error = viewModel.error {
                    Text(error)
                }
            }
        }
    }
} 