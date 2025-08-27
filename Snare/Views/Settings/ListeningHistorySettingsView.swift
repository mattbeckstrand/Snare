import SwiftUI

// MARK: - Listening History Settings
struct ListeningHistorySettingsView: View {
    @AppStorage("enableListeningHistory") private var enableHistory = true
    
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showEditHistoryView = false
    @State private var isLoadingProfile = false
    @State private var showBlockedSongsView = false
    
    var body: some View {
        List {
            Section("History Tracking") {
                Toggle("Enable Listening History", isOn: $enableHistory)
            }
            
            Section("Data Management") {
                Button(action: {
                    
                    if authViewModel.user == nil {
                        // Load the user profile first
                        isLoadingProfile = true
                        Task {
                            await authViewModel.refreshUser()
                            await MainActor.run {
                                isLoadingProfile = false
                                if authViewModel.user != nil {
                                    showEditHistoryView = true
                                } else {
                                }
                            }
                        }
                    } else {
                        showEditHistoryView = true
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
                    // Export functionality
                }
                .foregroundColor(.blue)

                Button("Clear History") {
                    // Clear functionality
                }
                .foregroundColor(.red)
                */
            }
            
            Section("Privacy & Control") {
                Button(action: {
                    // Show blocked songs management
                    showBlockedSongsView = true
                }) {
                    HStack {
                        Image(systemName: "slash.circle")
                        Text("Manage Blocked Songs")
                    }
                    .foregroundColor(.primary)
                }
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
                    }
                    .onDisappear {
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
                        }
                }
            }
        }
        .sheet(isPresented: $showBlockedSongsView) {
            BlockedSongsView()
                .environmentObject(authViewModel)
        }
    }
} 