import SwiftUI

struct BlockedSongsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var songBlockService = SongBlockService.shared
    @State private var blockedSongs: [Song] = []
    @State private var isLoading = true
    @State private var error: String?
    @State private var showingUnblockAlert = false
    @State private var songToUnblock: Song?
    
    var body: some View {
        List {
            if isLoading {
                HStack {
                    Spacer()
                    ProgressView()
                        .padding()
                    Spacer()
                }
            } else if let error = error {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundColor(.orange)
                        Text("Error loading blocked songs")
                            .font(.headline)
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                    Spacer()
                }
            } else if blockedSongs.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 16) {
                        Image(systemName: "music.note")
                            .font(.system(size: 50))
                            .foregroundColor(.secondary)
                        
                        VStack(spacing: 8) {
                            Text("No Blocked Songs")
                                .font(.headline)
                                .foregroundColor(.primary)
                            
                            Text("Songs you block won't count in your listening history or statistics")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding()
                    Spacer()
                }
            } else {
                ForEach(blockedSongs, id: \.id) { song in
                    BlockedSongRow(
                        song: song,
                        onUnblock: {
                            songToUnblock = song
                            showingUnblockAlert = true
                        }
                    )
                }
            }
        }
        .navigationTitle("Blocked Songs")
        .navigationBarTitleDisplayMode(.large)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .refreshable {
            await loadBlockedSongs()
        }
        .alert("Unblock Song", isPresented: $showingUnblockAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Unblock", role: .destructive) {
                if let song = songToUnblock {
                    Task {
                        await unblockSong(song)
                    }
                }
            }
        } message: {
            if let song = songToUnblock {
                Text("Are you sure you want to unblock \"\(song.title)\" by \(song.artist)? It will start counting in your listening history again.")
            }
        }
        .onAppear {
            Task {
                await loadBlockedSongs()
            }
        }
    }
    
    private func loadBlockedSongs() async {
        guard let currentUserId = authViewModel.user?.id,
              let userId = UUID(uuidString: currentUserId) else {
            error = "Unable to identify current user"
            isLoading = false
            return
        }
        
        isLoading = true
        error = nil
        
        do {
            let blockedSongIds = try await songBlockService.getBlockedSongs(for: userId)
            
            // Fetch song details for blocked songs
            var songs: [Song] = []
            for songId in blockedSongIds {
                if let song = try? await SupabaseService.shared.fetchSong(id: songId) {
                    songs.append(song)
                }
            }
            
            await MainActor.run {
                blockedSongs = songs
            }
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    private func unblockSong(_ song: Song) async {
        guard let currentUserId = authViewModel.user?.id,
              let userId = UUID(uuidString: currentUserId) else {
            return
        }
        
        do {
            try await songBlockService.unblockSong(userId: userId, songId: song.id)
            // Remove from local array
            await MainActor.run {
                blockedSongs.removeAll { $0.id == song.id }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct BlockedSongRow: View {
    let song: Song
    let onUnblock: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            // Album Artwork
            ArtworkView(item: .song(song))
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            
            // Song Info
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                
                Text(song.artist)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Unblock Button
            Button(action: onUnblock) {
                Text("Unblock")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.blue.opacity(0.1))
                    )
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        BlockedSongsView()
            .environmentObject(AuthViewModel())
    }
}
