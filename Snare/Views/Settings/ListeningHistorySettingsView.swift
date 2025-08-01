import SwiftUI

// MARK: - Listening History Settings
struct ListeningHistorySettingsView: View {
    @AppStorage("enableListeningHistory") private var enableHistory = true
    @AppStorage("shareListeningWithFriends") private var shareWithFriends = true
    @AppStorage("includeSkippedSongs") private var includeSkipped = false
    
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showEditHistoryView = false
    @State private var isLoadingProfile = false
    
    var body: some View {
        List {
            Section("History Tracking") {
                Toggle("Enable Listening History", isOn: $enableHistory)
                Toggle("Share with Friends", isOn: $shareWithFriends)
                Toggle("Include Skipped Songs", isOn: $includeSkipped)
            }
            
            Section("Data Management") {
                Button(action: {
                    print("🐛 [ListeningHistorySettingsView] Edit Listening History button tapped")
                    print("🐛 [ListeningHistorySettingsView] authViewModel.user: \(String(describing: authViewModel.user?.display_name ?? authViewModel.user?.username))")
                    print("🐛 [ListeningHistorySettingsView] authViewModel.user is nil: \(authViewModel.user == nil)")
                    
                    if authViewModel.user == nil {
                        // Load the user profile first
                        isLoadingProfile = true
                        Task {
                            print("🐛 [ListeningHistorySettingsView] Loading user profile...")
                            await authViewModel.refreshUser()
                            await MainActor.run {
                                isLoadingProfile = false
                                if authViewModel.user != nil {
                                    print("🐛 [ListeningHistorySettingsView] User loaded successfully, showing edit view")
                                    showEditHistoryView = true
                                } else {
                                    print("🐛 [ListeningHistorySettingsView] Failed to load user profile")
                                }
                            }
                        }
                    } else {
                        showEditHistoryView = true
                        print("🐛 [ListeningHistorySettingsView] showEditHistoryView set to: \(showEditHistoryView)")
                    }
                }) {
                    HStack {
                        if isLoadingProfile {
                            ProgressView()
                                .scaleEffect(0.8)
                                .frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "pencil")
                        }
                        Text("Edit Listening History")
                    }
                    .foregroundColor(.primary)
                }
                .disabled(isLoadingProfile)
                
                /*
                HStack {
                    Text("Total Tracked")
                    Spacer()
                    Text("5,247 songs")
                        .foregroundColor(.secondary)
                }

                Button("Export History") {
                    // TODO: Export functionality
                }
                .foregroundColor(.blue)

                Button("Clear History") {
                    // TODO: Clear functionality
                }
                .foregroundColor(.red)
                */
            }
        }
        .navigationTitle("Listening History")
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(isPresented: $showEditHistoryView) {
            Group {
                if let currentUser = authViewModel.user {
                    ListeningHistoryEditView(
                        profile: currentUser,
                        mode: .full
                    )
                    .environmentObject(authViewModel)
                    .onAppear {
                        print("🐛 [ListeningHistorySettingsView] fullScreenCover triggered, showEditHistoryView: \(showEditHistoryView)")
                        print("🐛 [ListeningHistorySettingsView] authViewModel.user in cover: \(String(describing: authViewModel.user?.display_name ?? authViewModel.user?.username))")
                        print("🐛 [ListeningHistorySettingsView] Creating ListeningHistoryEditView for user: \(currentUser.display_name ?? currentUser.username ?? "Unknown")")
                        print("🐛 [ListeningHistorySettingsView] ListeningHistoryEditView appeared")
                    }
                    .onDisappear {
                        print("🐛 [ListeningHistorySettingsView] ListeningHistoryEditView disappeared")
                    }
                } else {
                    Color.red
                        .overlay(
                            VStack {
                                Text("DEBUG: User is nil")
                                    .foregroundColor(.white)
                                    .font(.title)
                                Button("Close") {
                                    showEditHistoryView = false
                                }
                                .padding()
                                .background(Color.white)
                                .foregroundColor(.black)
                                .cornerRadius(8)
                            }
                        )
                        .onAppear {
                            print("🐛 [ListeningHistorySettingsView] ERROR: authViewModel.user is nil, showing debug view")
                            print("🐛 [ListeningHistorySettingsView] authViewModel.user is nil in cover: \(authViewModel.user == nil)")
                        }
                }
            }
        }
    }
} 