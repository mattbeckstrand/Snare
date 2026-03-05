import SwiftUI

struct SongListenersSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @State private var listeners: [Profile] = []
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    
    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading listeners…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if listeners.isEmpty {
                    Text("No listens yet")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    List(listeners) { profile in
                        if let userID = UUID(uuidString: profile.id) {
                            NavigationLink(destination: UserProfileView(userID: userID)) {
                                HStack {
                                    ProfileAvatar.small(avatarUrl: profile.avatar_url)
                                    Text(profile.display_name ?? profile.username ?? "Unknown")
                                }
                            }
                        } else {
                            HStack {
                                ProfileAvatar.small(avatarUrl: profile.avatar_url)
                                Text(profile.display_name ?? profile.username ?? "Unknown")
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Listeners")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear(perform: loadListeners)
    }
    
    private func loadListeners() {
        Task {
            do {
                let fetched = try await SupabaseService.shared.fetchListenersForSong(songId: song.id)
                await MainActor.run {
                    self.listeners = fetched
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load listeners"
                    self.isLoading = false
                }
            }
        }
    }
} 