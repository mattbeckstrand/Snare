import SwiftUI

struct UserPlaylistsView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @State private var selectedPlaylist: Playlist?
    @State private var showPlaylistDetail = false
    @State private var playlistSongs: [Song] = []
    @State private var isLoadingPlaylistSongs = false
    
    var body: some View {
        VStack(spacing: 0) {
            if viewModel.playlists.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .appTextStyle(.display)
                        .foregroundColor(.secondary)
                    
                    VStack(spacing: 8) {
                        Text("No playlists")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text("This user hasn't shared any playlists yet")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                // Display playlists in a 2-column grid - exact same as current user's PlaylistsView
                VStack(alignment: .leading, spacing: 16) {
                    // Section Header - exact same as current user's PlaylistsView
                    HStack {
                        Text("Playlists")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    
                    // Add info message about Apple Music playlists if any are present
                    if viewModel.playlists.contains(where: { $0.platform == "apple_music" }) {
                        VStack(spacing: 4) {
                            HStack {
                                Image(systemName: "info.circle")
                                    .appTextStyle(.caption)
                                    .foregroundColor(.blue)
                                Text("Apple Music personal playlists need to be shared publicly to be accessible")
                                    .appTextStyle(.caption)
                                    .foregroundColor(.blue)
                                Spacer()
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                    }
                    
                    // Playlists Grid - 2 columns - exact same as current user's PlaylistsView
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ], spacing: 16) {
                        ForEach(viewModel.playlists, id: \.id) { playlist in
                            UserPlaylistGridCard(
                                playlist: playlist,
                                onTap: {
                                    selectedPlaylist = playlist
                                    showPlaylistDetail = true
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .sheet(isPresented: $showPlaylistDetail) {
            if let playlist = selectedPlaylist {
                PlaylistDetailModalView(
                    playlist: playlist,
                    songs: playlistSongs,
                    isLoading: isLoadingPlaylistSongs
                )
            }
        }
        .onChange(of: selectedPlaylist) { _, playlist in
            if let playlist = playlist {
                loadPlaylistSongs(playlist: playlist)
            }
        }
        .onAppear {
        }
    }
    
    private func loadPlaylistSongs(playlist: Playlist) {
        isLoadingPlaylistSongs = true
        playlistSongs = []
        
        Task {
            do {
                let musicServiceManager = MusicServiceManager.shared
                // Use the public playlist method for other users' playlists
                let songs = try await musicServiceManager.getPublicPlaylistTracks(playlist)
                
                // If zero songs returned (or private), fall back to cached copy
                var finalSongs = songs
                if finalSongs.isEmpty {
                    let cached = try await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id)
                    if !cached.isEmpty {
                        finalSongs = cached
                    }
                }
                
                // Use whatever we ended up with
                await MainActor.run {
                    self.playlistSongs = finalSongs
                    self.isLoadingPlaylistSongs = false
                }
            } catch {
                // Try cached tracks first (await outside MainActor)
                let cached = try? await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id)
                await MainActor.run {
                    self.isLoadingPlaylistSongs = false
                    if let cached = cached, !cached.isEmpty {
                        self.playlistSongs = cached
                        return
                    }
                    
                    // Provide more user-friendly error messages based on the specific error
                    let errorMessage: String
                    if error.localizedDescription.contains("private") {
                        errorMessage = "This playlist is private and cannot be accessed."
                    } else if error.localizedDescription.contains("not found") {
                        errorMessage = "This playlist is no longer available."
                    } else if error.localizedDescription.contains("not available") {
                        errorMessage = "This playlist is not available in the music catalog."
                    } else if error.localizedDescription.contains("not authorized") {
                        errorMessage = "Unable to access this playlist. It may require authentication."
                    } else if error.localizedDescription.contains("Invalid playlist ID") {
                        errorMessage = "This playlist ID is not valid."
                    } else if error.localizedDescription.contains("Apple Music playlist") && error.localizedDescription.contains("public catalog") {
                        errorMessage = "This Apple Music playlist is not publicly accessible. Personal playlists need to be shared publicly to be viewed by others."
                    } else if error.localizedDescription.contains("Apple Music playlist") && error.localizedDescription.contains("private") {
                        errorMessage = "This Apple Music playlist is private. The playlist owner needs to make it public to share it."
                    } else {
                        errorMessage = "Unable to load playlist tracks. Please try again later."
                    }
                    
                    
                    // Set an empty array to trigger the "Unable to load songs" UI
                    self.playlistSongs = []
                }
            }
        }
    }
}

struct UserPlaylistGridCard: View {
    let playlist: Playlist
    let onTap: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            // Playlist artwork - smaller size - exact same as current user's PlaylistGridCard
            ArtworkView(item: .playlist(name: playlist.name, url: playlist.artworkUrl))
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            // Playlist details - exact same as current user's PlaylistGridCard
            VStack(spacing: 2) {
                Text(playlist.name)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                HStack(spacing: 4) {
                    if let owner = playlist.owner {
                        Text("by \(owner)")
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    if playlist.owner == "You" {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.blue)
                    } else if !playlist.isPublic {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.orange)
                    }
                }
                
                Text("\(playlist.trackCount) tracks")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
    }
}

