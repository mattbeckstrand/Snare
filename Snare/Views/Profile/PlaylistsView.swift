import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct PlaylistsView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @State private var selectedPlaylist: Playlist?
    @State private var showPlaylistDetail = false
    @State private var playlistSongs: [Song] = []
    @State private var isLoadingPlaylistSongs = false
    @State private var selectedPlaylistIds: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
    @State private var showDeleteConfirmation = false
    
    var body: some View {
        // Make filteredPlaylists available everywhere in the body
        let filteredPlaylists = viewModel.playlists.filter { selectedPlaylistIds.contains($0.id) }
        
        VStack(spacing: 0) {
            if viewModel.isLoadingPlaylists {
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Loading playlists...")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 40)
            } else if let error = viewModel.playlistError {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 32))
                        .foregroundColor(.orange)
                    Text("Error loading playlists")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                    Text(error)
                        .appTextStyle(.secondary)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                    
                    Button("Try Again") {
                        Task {
                            await viewModel.refreshPlaylists()
                        }
                    }
                    .appTextStyle(.secondary)
                    .foregroundColor(.blue)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.blue.opacity(0.1))
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 40)
            } else if viewModel.playlists.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No playlists found")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                    Text("Connect your music platforms to see your playlists. Apple Music includes both personal and curated playlists.")
                        .appTextStyle(.secondary)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 40)
            } else if filteredPlaylists.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No playlists selected")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                    Text("Tap 'Add Playlists' to choose which playlists to show on your profile.")
                        .appTextStyle(.secondary)
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                    
                    // Debug info for platform connections
                    VStack(spacing: 8) {
                        Text("Debug Info:")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.orange)
                        Text("Total playlists loaded: \(viewModel.playlists.count)")
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                        if let error = viewModel.playlistError {
                            Text("Error: \(error)")
                                .font(.system(size: 12))
                                .foregroundColor(.red)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 40)
            } else {
                // Display selected playlists in a 2-column grid
                VStack(alignment: .leading, spacing: 16) {
                    // Section Header
                    HStack {
                        Text("My Playlists")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.black)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    
                    // Playlists Grid - 2 columns
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ], spacing: 16) {
                        ForEach(filteredPlaylists, id: \.id) { playlist in
                            PlaylistGridCard(
                                playlist: playlist,
                                onTap: {
                                    selectedPlaylist = playlist
                                    showPlaylistDetail = true
                                },
                                onDelete: {
                                    // Remove from selected playlists
                                    selectedPlaylistIds.remove(playlist.id)
                                    UserDefaults.standard.set(Array(selectedPlaylistIds), forKey: "selectedPlaylistIds")
                                },
                                onLongPress: {
                                    // Show delete confirmation
                                    selectedPlaylist = playlist
                                    showDeleteConfirmation = true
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
        .onChange(of: selectedPlaylistIds) { _, _ in
            // Refresh the view when playlist selection changes
        }
        .onAppear {
            // Refresh selectedPlaylistIds when view appears
            selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("PlaylistsUpdated"))) { _ in
            // Refresh selectedPlaylistIds when notification is received
            selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
            
            // Sync to database for friends to see
            Task {
                if let userId = AuthService.shared.session?.user.id {
                    do {
                        try await UserPlaylistService.shared.syncUserPlaylistsFromUserDefaults(for: userId.uuidString)
                    } catch {
                    }
                }
            }
        }
        .confirmationDialog("Remove Playlist", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("Remove from Profile", role: .destructive) {
                if let playlist = selectedPlaylist {
                    selectedPlaylistIds.remove(playlist.id)
                    UserDefaults.standard.set(Array(selectedPlaylistIds), forKey: "selectedPlaylistIds")
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            if let playlist = selectedPlaylist {
                Text("This will remove \"\(playlist.name)\" from your profile. The playlist itself will not be deleted.")
            }
        }
    }
    
    private func loadPlaylistSongs(playlist: Playlist) {
        isLoadingPlaylistSongs = true
        playlistSongs = []
        
        Task {
            // For Apple Music playlists, try cached tracks first since many are private
            if playlist.platform == "apple_music" {
                if let cached = try? await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id), !cached.isEmpty {
                    await MainActor.run {
                        self.playlistSongs = cached
                        self.isLoadingPlaylistSongs = false
                    }
                    return
                }
            }
            
            // If no cached tracks or not Apple Music, try API
            do {
                let musicServiceManager = MusicServiceManager.shared
                let songs = try await musicServiceManager.getPlaylistTracks(playlist)
                
                await MainActor.run {
                    self.playlistSongs = songs
                    self.isLoadingPlaylistSongs = false
                }
            } catch {
                // Handle error and try cached tracks as fallback
                await MainActor.run {
                    self.isLoadingPlaylistSongs = false
                }
                
                // Try to get cached tracks as final fallback
                if let cached = try? await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id), !cached.isEmpty {
                    await MainActor.run {
                        self.playlistSongs = cached
                    }
                    return
                }
                
                // Log error
            }
        }
    }
}

struct PlaylistGridCard: View {
    let playlist: Playlist
    let onTap: () -> Void
    let onDelete: () -> Void
    let onLongPress: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            // Playlist artwork - smaller size
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 80, height: 80)
                
                if let artworkUrl = playlist.artworkUrl, let url = URL(string: artworkUrl) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 24))
                                .foregroundColor(.gray)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 24))
                        .foregroundColor(.gray)
                }
            }

            // Playlist details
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
        .onLongPressGesture(minimumDuration: 0.5) {
            onLongPress()
        }
    }
}

struct PlaylistDetailModalView: View {
    let playlist: Playlist
    let songs: [Song]
    let isLoading: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var scrollOffset: CGFloat = 0
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Scrollable content with header that hides on scroll
                ScrollView {
                    VStack(spacing: 0) {
                        // Playlist header with centered artwork that scrolls out of view
                        VStack(spacing: 16) {
                            // Centered playlist artwork - smaller size
                            ZStack {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.gray.opacity(0.1))
                                    .frame(width: 80, height: 80)
                                
                                if let artworkUrl = playlist.artworkUrl, let url = URL(string: artworkUrl) {
                                    AsyncImage(url: url) { phase in
                                        if let image = phase.image {
                                            image
                                                .resizable()
                                                .aspectRatio(contentMode: .fill)
                                        } else {
                                            Image(systemName: "music.note.list")
                                                .font(.system(size: 24))
                                                .foregroundColor(.gray)
                                        }
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                } else {
                                    Image(systemName: "music.note.list")
                                        .font(.system(size: 24))
                                        .foregroundColor(.gray)
                                }
                            }
                            
                            // Playlist info
                            VStack(spacing: 4) {
                                Text(playlist.name)
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundColor(.black)
                                    .multilineTextAlignment(.center)
                                
                                HStack(spacing: 4) {
                                    if let owner = playlist.owner {
                                        Text("by \(owner)")
                                            .appTextStyle(.secondary)
                                            .foregroundColor(.secondary)
                                    }
                                    
                                    if playlist.owner == "You" {
                                        Image(systemName: "person.circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(.blue)
                                    } else if !playlist.isPublic {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(.orange)
                                    }
                                    
                                    Text("• \(songs.count) tracks")
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.secondary)
                                }
                                
                                // Add to Platform and Play buttons
                                VStack(spacing: 8) {
                                    AddToPlatformButton(playlist: playlist, songs: songs)
                                    if !songs.isEmpty {
                                        PlayPlaylistButton(songs: songs)
                                    }
                                }
                                .padding(.top, 12)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 24)
                        .background(
                            GeometryReader { geometry in
                                Color.clear
                                    .preference(key: ScrollOffsetPreferenceKey.self, value: geometry.frame(in: .named("scroll")).minY)
                            }
                        )
                        
                        // Songs list
                        if isLoading {
                            VStack(spacing: 16) {
                                ProgressView()
                                    .scaleEffect(1.2)
                                Text("Loading songs...")
                                    .appTextStyle(.body)
                                    .foregroundColor(.gray)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                        } else if songs.isEmpty {
                            VStack(spacing: 16) {
                                Image(systemName: "exclamationmark.triangle")
                                    .font(.system(size: 32))
                                    .foregroundColor(.orange)
                                Text("Unable to load songs")
                                    .appTextStyle(.body)
                                    .foregroundColor(.gray)
                                Text("This playlist may be private, no longer available, or there was an error loading the tracks. For Apple Music playlists, personal playlists need to be shared publicly to be accessible.")
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.gray.opacity(0.7))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 20)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                                    PlaylistSongRow(song: song, rank: index + 1)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 20)
                        }
                    }
                }
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    scrollOffset = value
                }
            }
            .navigationTitle(scrollOffset < -150 ? playlist.name : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(.blue)
                }
            }
        }
        .onAppear {
            
            // Debug which condition is being met
            if isLoading {
            } else if songs.isEmpty {
            } else {
            }
        }
    }
}

struct AddToPlatformButton: View {
    let playlist: Playlist
    let songs: [Song]
    @State private var showConfirmation = false
    @State private var platformAddedTo: String?
    @State private var isAdding = false
    @State private var errorMessage: String?
    @State private var isSpotifyAuthorized = false
    @State private var isAppleMusicAuthorized = false
    
    var body: some View {
        Button(action: {
            showConfirmation = true
        }) {
            HStack {
                Image(systemName: "plus.circle.fill")
                Text("Add to My Music")
            }
            .appTextStyle(.secondary)
            .foregroundColor(.blue)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(Color.blue.opacity(0.1))
            )
        }
        .disabled(isAdding)
        .confirmationDialog("Add to which platform?", isPresented: $showConfirmation, titleVisibility: .visible) {
            if isSpotifyAuthorized {
                Button("Add to Spotify") {
                    Task {
                        await addPlaylistToPlatform("spotify")
                    }
                }
            }
            if isAppleMusicAuthorized {
                Button("Add to Apple Music") {
                    Task {
                        await addPlaylistToPlatform("apple_music")
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert(isPresented: .constant(platformAddedTo != nil || errorMessage != nil), content: {
            if let platform = platformAddedTo {
                return Alert(
                    title: Text("Playlist Added"),
                    message: Text("Successfully added \"\(playlist.name)\" to your \(platform) library."),
                    dismissButton: .default(Text("OK")) {
                        platformAddedTo = nil
                    }
                )
            } else if let error = errorMessage {
                return Alert(
                    title: Text("Error"),
                    message: Text(error),
                    dismissButton: .default(Text("OK")) {
                        errorMessage = nil
                    }
                )
            }
            return Alert(title: Text("")) // Should not happen
        })
        .onAppear {
            Task {
                let spotifyAuthFlag = SpotifyAuthService.shared.isAuthorized
                let spotifyTokens = try? await SpotifyAuthService.shared.getTokens()
                let appleAuthFlag = await AppleMusicAuthService.shared.isAuthorized()
                isSpotifyAuthorized = spotifyAuthFlag
                isAppleMusicAuthorized = appleAuthFlag
            }
        }
    }
    
    private func addPlaylistToPlatform(_ platform: String) async {
        isAdding = true
        errorMessage = nil
        platformAddedTo = nil
        
        do {
            let musicServiceManager = MusicServiceManager.shared
            
            // Use the songs that are already loaded instead of fetching them again
            guard !songs.isEmpty else {
                errorMessage = "No songs available to add to playlist."
                isAdding = false
                return
            }
            
            // Call the appropriate service directly with the songs we already have
            switch platform {
            case "spotify":
                guard SpotifyAuthService.shared.isAuthorized else {
                    errorMessage = "Spotify is not connected."
                    isAdding = false
                    return
                }
                try await musicServiceManager.spotifyService.addPlaylistToLibrary(
                    name: playlist.name, 
                    description: playlist.description, 
                    tracks: songs
                )
                
            case "apple_music":
                guard await AppleMusicAuthService.shared.isAuthorized() else {
                    errorMessage = "Apple Music is not connected."
                    isAdding = false
                    return
                }
                try await musicServiceManager.appleMusicService.addPlaylistToLibrary(
                    name: playlist.name,
                    description: playlist.description,
                    tracks: songs
                )
                
            default:
                errorMessage = "Unsupported platform: \(platform)"
                isAdding = false
                return
            }
            
            platformAddedTo = platform == "spotify" ? "Spotify" : "Apple Music"
#if canImport(UIKit)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
#endif
        } catch {
            errorMessage = "Failed to add playlist: \(error.localizedDescription)"
        }
        
        isAdding = false
    }
}

// MARK: - Play Playlist Button
struct PlayPlaylistButton: View {
    let songs: [Song]
    @ObservedObject private var player = MusicServiceManager.shared

    var body: some View {
        let isCurrent = player.currentSong?.id == songs.first?.id && player.isPlaying

        Button(action: {
            Task {
                if isCurrent {
                    try? await MusicServiceManager.shared.pausePlayback()
                } else if let first = songs.first {
                    _ = try? await MusicServiceManager.shared.playSong(first)
                }
            }
        }) {
            HStack {
                Image(systemName: isCurrent ? "pause.circle.fill" : "play.circle.fill")
                Text(isCurrent ? "Pause" : "Play")
            }
            .appTextStyle(.secondary)
            .foregroundColor(.purple)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.purple.opacity(0.1)))
        }
        .disabled(songs.isEmpty)
    }
}

// Playlist song row styled like ListensWrappedView but without rank numbers and listen counts
struct PlaylistSongRow: View {
    let song: Song
    let rank: Int
    @State private var showActionDialog = false
    @State private var showSongDetail = false
    @State private var showReviewModal = false
    @State private var showDiscoverySheet = false
    
    var body: some View {
        // Same design as TopMusicRow from ListensWrappedView but without purple numbers and listen counts
        HStack(spacing: 8) {
            // Album artwork - clickable to go to song detail
            Button(action: {
                showSongDetail = true
            }) {
                MusicArtworkView(song: song)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(PlainButtonStyle())

            // Song details - clickable to go to song detail
            Button(action: {
                showSongDetail = true
            }) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title)
                        .appTextStyle(.secondary)
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(song.artist)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .buttonStyle(PlainButtonStyle())

            Spacer()
        }
        .padding(.vertical, 4)
        .background(
            NavigationLink(
                destination: NewSongDetailView(song: song),
                isActive: $showSongDetail
            ) {
                EmptyView()
            }
            .hidden()
        )
        .contentShape(Rectangle())
        .onTapGesture {
            showSongDetail = true
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            showActionDialog = true
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Recommend Song") {
                showDiscoverySheet = true
            }
            Button("Cancel", role: .cancel) { }
        }
        .sheet(isPresented: $showReviewModal) {
            UnifiedReviewView.create(
                for: song,
                isPresented: $showReviewModal,
                onSuccess: {
                    // Review was added successfully
                }
            )
        }
        .sheet(isPresented: $showDiscoverySheet) {
            ShareDiscoverySheet(song: song) {
                showDiscoverySheet = false
            }
        }
    }
} 

// Playlist selection sheet
struct PlaylistSelectorSheet: View {
    let allPlaylists: [Playlist]
    @State var selectedIds: Set<String>
    let onDone: (Set<String>) -> Void
    let onCancel: () -> Void
    @State private var selectedPlaylistForDetail: Playlist?
    @State private var showPlaylistDetail = false
    @State private var playlistSongs: [Song] = []
    @State private var isLoadingPlaylistSongs = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Section Header - exact same as ListensWrappedView
                HStack {
                    Text("Select Playlists")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                
                // Playlists List - exact same design as ListensWrappedView
                if allPlaylists.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 32))
                            .foregroundColor(.gray.opacity(0.5))
                        Text("No playlists found")
                            .appTextStyle(.body)
                            .foregroundColor(.gray)
                        Text("Connect your music platforms to see your playlists. Apple Music includes both personal and curated playlists.")
                            .appTextStyle(.secondary)
                            .foregroundColor(.gray.opacity(0.7))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 40)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            // Add info message about Apple Music playlists
                            if allPlaylists.contains(where: { $0.platform == "apple_music" }) {
                                VStack(spacing: 4) {
                                    HStack {
                                        Image(systemName: "info.circle")
                                            .appTextStyle(.caption)
                                            .foregroundColor(.blue)
                                        Text("Includes your personal playlists and curated Apple Music playlists")
                                            .appTextStyle(.caption)
                                            .foregroundColor(.blue)
                                        Spacer()
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.bottom, 8)
                            }
                            
                            ForEach(allPlaylists, id: \.id) { playlist in
                                PlaylistSelectorRow(
                                    playlist: playlist,
                                    isSelected: selectedIds.contains(playlist.id),
                                    onToggle: {
                                        if selectedIds.contains(playlist.id) {
                                            selectedIds.remove(playlist.id)
                                        } else {
                                            selectedIds.insert(playlist.id)
                                        }
                                    },
                                    onViewSongs: {
                                        selectedPlaylistForDetail = playlist
                                        loadPlaylistSongs(playlist: playlist)
                                        showPlaylistDetail = true
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                }
                
                Spacer()
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(content: {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { onCancel() }
                        .foregroundColor(.blue)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { onDone(selectedIds) }
                        .foregroundColor(.blue)
                        .disabled(selectedIds.isEmpty)
                }
            })
        }
        .sheet(isPresented: $showPlaylistDetail) {
            if let playlist = selectedPlaylistForDetail {
                PlaylistDetailModalView(
                    playlist: playlist,
                    songs: playlistSongs,
                    isLoading: isLoadingPlaylistSongs
                )
            }
        }
        .onAppear {
            print("🔗 PlaylistSelectorSheet: Sheet appeared with \(allPlaylists.count) playlists")
            print("🔗 PlaylistSelectorSheet: Selected IDs: \(selectedIds)")
            
            // Log playlist details for debugging
            for (index, playlist) in allPlaylists.enumerated() {
                print("🔗 PlaylistSelectorSheet: Playlist \(index + 1): \(playlist.name) (\(playlist.platform))")
            }
        }
    }
    
    private func loadPlaylistSongs(playlist: Playlist) {
        isLoadingPlaylistSongs = true
        playlistSongs = []
        
        Task {
            do {
                let musicServiceManager = MusicServiceManager.shared
                let songs = try await musicServiceManager.getPlaylistTracks(playlist)
                
                await MainActor.run {
                    self.playlistSongs = songs
                    self.isLoadingPlaylistSongs = false
                }
            } catch {

                // Try cached tracks (can be awaited outside MainActor)
                let cached = try? await UserPlaylistService.shared.fetchCachedTracks(for: playlist.id)
                await MainActor.run {
                    self.isLoadingPlaylistSongs = false
                    if let cached = cached, !cached.isEmpty {
                        self.playlistSongs = cached
                        return
                    }
                }
                
                // Log error
            }
        }
    }
}

struct PlaylistSelectorRow: View {
    let playlist: Playlist
    let isSelected: Bool
    let onToggle: () -> Void
    let onViewSongs: () -> Void
    
    var body: some View {
        // Exact same design as TopMusicRow from ListensWrappedView
        HStack(spacing: 8) {
            // Selection indicator (instead of rank)
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundColor(isSelected ? .blue : .gray)
            }
            .buttonStyle(PlainButtonStyle())
            .frame(width: 22, alignment: .leading)

            // Playlist artwork
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 44, height: 44)
                
                if let artworkUrl = playlist.artworkUrl, let url = URL(string: artworkUrl) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "music.note.list")
                                .appTextStyle(.body)
                                .foregroundColor(.gray)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                } else {
                    Image(systemName: "music.note.list")
                        .appTextStyle(.body)
                        .foregroundColor(.gray)
                }
            }

            // Playlist details
            VStack(alignment: .leading, spacing: 1) {
                Text(playlist.name)
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if let owner = playlist.owner {
                        Text("by \(owner)")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    if playlist.owner == "You" {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.blue)
                    } else if !playlist.isPublic {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.orange)
                    }
                    
                    Spacer()
                    
                    Text("\(playlist.trackCount) tracks")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // View songs button
            Button(action: onViewSongs) {
                HStack(spacing: 3) {
                    Image(systemName: "music.note.list")
                        .appTextStyle(.caption)
                        .foregroundColor(.blue)
                    Text("\(playlist.trackCount)")
                        .appTextStyle(.caption)
                        .foregroundColor(.blue)
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.vertical, 4)
    }
} 
