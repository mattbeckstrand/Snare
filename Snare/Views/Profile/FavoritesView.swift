import SwiftUI

struct FavoritesView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedFavoritesTab: ProfileView.FavoritesTab
    @Binding var selectedSong: Song?
    @Binding var selectedAlbum: Album?
    @Binding var selectedArtist: IdentifiableString?
    @Binding var refreshTrigger: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            // Favorites header
            HStack {
                Text("Favorites")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
            
            // Icon-based favorites navigation
            HStack(spacing: 16) {
                ForEach(ProfileView.FavoritesTab.allCases, id: \.self) { tab in
                    Button(action: { 
                        withAnimation(.easeInOut(duration: 0.25)) {
                            selectedFavoritesTab = tab
                        }
                    }) {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(selectedFavoritesTab == tab ? Color.black : Color.gray.opacity(0.1))
                                    .frame(width: 60, height: 60)
                                
                                Image(systemName: tab.icon)
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundColor(selectedFavoritesTab == tab ? .white : .gray)
                            }
                            
                            Text(tab.label)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundColor(selectedFavoritesTab == tab ? .black : .gray)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            
            // Content based on selection
            VStack(alignment: .leading, spacing: 0) {
                switch selectedFavoritesTab {
                case .songs:
                    FavoriteSongsSection(
                        profileViewModel: profileViewModel,
                        selectedSong: $selectedSong,
                        refreshTrigger: $refreshTrigger
                    )
                case .albums:
                    FavoriteAlbumsSection(
                        profileViewModel: profileViewModel,
                        selectedAlbum: $selectedAlbum,
                        refreshTrigger: $refreshTrigger
                    )
                case .artists:
                    FavoriteArtistsSection(
                        profileViewModel: profileViewModel,
                        selectedArtist: $selectedArtist,
                        refreshTrigger: $refreshTrigger
                    )
                }
            }
            .padding(.top, 16)
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                // Trigger refresh when app becomes active
                refreshTrigger.toggle()
            }
        }
    }
}

// MARK: - Favorite Songs Section
struct FavoriteSongsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedSong: Song?
    @Binding var refreshTrigger: Bool
    @State private var songRatings: [UUID: Int] = [:]
    @State private var loadingTask: Task<Void, Never>?
    @State private var songToDelete: Song?
    @State private var showDeleteConfirmation = false
    @State private var showAllSongs = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with See All button
            HStack {
                Text("Songs")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                if !profileViewModel.favoriteSongs.isEmpty && profileViewModel.favoriteSongs.count > 6 {
                    Button("See All") {
                        showAllSongs = true
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 24)
            
            // Search bar (only when adding new songs)
            if !profileViewModel.songSearchText.isEmpty || profileViewModel.isSearchingSongs {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                        .font(.system(size: 16))
                    TextField("Search for songs...", text: $profileViewModel.songSearchText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .font(.system(size: 16, design: .rounded))
                }
                .padding(16)
                .background(Color.gray.opacity(0.06))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                )
                .padding(.horizontal, 24)
            }
            
            // Add song button
            if profileViewModel.songSearchText.isEmpty && !profileViewModel.isSearchingSongs {
                Button(action: {
                    profileViewModel.songSearchText = " " // Trigger search
                }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.blue)
                        Text("Add Song")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(8)
                }
                .padding(.horizontal, 24)
            }
            
            // Search results
            if profileViewModel.isSearchingSongs {
                ProgressView()
                    .padding(.leading, 24)
            } else if !profileViewModel.debouncedSongResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profileViewModel.debouncedSongResults, id: \.id) { song in
                        let isAlreadyFavorited = profileViewModel.favoriteSongs.contains(where: { $0.id == song.id })
                        
                        Button(action: { 
                            if !isAlreadyFavorited {
                                selectedSong = song
                            }
                        }) {
                            HStack {
                                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color(.systemGray5)
                                }
                                .frame(width: 40, height: 40)
                                .cornerRadius(6)
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title)
                                        .font(.body)
                                        .foregroundColor(.primary)
                                    Text(song.artist)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                Spacer()
                                
                                if isAlreadyFavorited {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                } else {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundColor(.blue)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .disabled(isAlreadyFavorited)
                        .opacity(isAlreadyFavorited ? 0.6 : 1.0)
                    }
                }
                .padding(.horizontal, 24)
            }
            
            // Favorites grid (limited to 6 items)
            if profileViewModel.favoriteSongs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite songs yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("Add songs you love to see them here")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                let displayedSongs = Array(profileViewModel.favoriteSongs.prefix(6))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(displayedSongs, id: \.id) { song in
                        CompactFavoriteSongCard(
                            song: song,
                            rating: Binding(
                                get: { songRatings[song.id] ?? 0 },
                                set: { newRating in
                                    songRatings[song.id] = newRating
                                    Task {
                                        await profileViewModel.updateSongRating(song, rating: newRating)
                                    }
                                }
                            ),
                            profileViewModel: profileViewModel,
                            onTap: { selectedSong = song },
                            onDelete: {
                                songToDelete = song
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .sheet(isPresented: $showAllSongs) {
            FavoriteSongsView(favoriteSongs: $profileViewModel.favoriteSongs, 
                             ratings: $songRatings,
                             profileViewModel: profileViewModel,
                             onSelect: { song in selectedSong = song },
                             onDelete: { song in 
                                songToDelete = song
                                showDeleteConfirmation = true
                             })
        }
        .onAppear {
            if songRatings.isEmpty {
                Task {
                    await loadSongRatings()
                }
            }
        }
        .onChange(of: profileViewModel.favoriteSongs) { _ in
            Task {
                await loadSongRatings()
            }
        }
        .onChange(of: songRatings) { _ in
            // Force view refresh when ratings change
    
        }
        .onChange(of: refreshTrigger) { _ in
            // Refresh ratings when trigger changes

            Task {
                await loadSongRatings()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            // Refresh ratings when app comes to foreground
            Task {
                await loadSongRatings()
            }
        }
        .onDisappear {
            loadingTask?.cancel()
        }
        .confirmationDialog(
            "Remove from Favorites",
            isPresented: $showDeleteConfirmation,
            presenting: songToDelete
        ) { song in
            Button("Remove", role: .destructive) {
                Task {
                    await profileViewModel.removeFavoriteSong(song)
                    songToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { 
                songToDelete = nil
            }
        } message: { song in
            Text("Are you sure you want to remove \"\(song.title)\" from your favorites?")
        }
    }
    
    private func addSongToFavorites(_ song: Song) {
        // Check if song is already in favorites
        guard !profileViewModel.favoriteSongs.contains(where: { $0.id == song.id }) else {
            return
        }
        
        Task {
            await profileViewModel.addFavoriteSong(song)
        }
        profileViewModel.songSearchText = ""
        profileViewModel.debouncedSongResults = []
    }
    
    private func loadSongRatings() {
        // Cancel any existing loading task
        loadingTask?.cancel()
        
        loadingTask = Task {
            var ratings: [UUID: Int] = [:]
            
            for song in profileViewModel.favoriteSongs {
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                do {
                    if let rating = try await profileViewModel.getSongRating(song) {
                        ratings[song.id] = rating
                    }
                } catch {
                    // Handle error silently, continue with other songs
                    continue
                }
            }
            
            // Only update if task wasn't cancelled
            if !Task.isCancelled {
                await MainActor.run {
                    self.songRatings = ratings
                }
            }
        }
    }
    
    func refreshRatings() {
        loadSongRatings()
    }
}

// MARK: - Favorite Albums Section
struct FavoriteAlbumsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedAlbum: Album?
    @Binding var refreshTrigger: Bool
    @State private var albumRatings: [String: Int] = [:]
    @State private var loadingTask: Task<Void, Never>?
    @State private var albumToDelete: Album?
    @State private var showDeleteConfirmation = false
    @State private var showAllAlbums = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with See All button
            HStack {
                Text("Albums")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                if !profileViewModel.favoriteAlbums.isEmpty && profileViewModel.favoriteAlbums.count > 6 {
                    Button("See All") {
                        showAllAlbums = true
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 24)
            
            // Search bar (only when adding new albums)
            if !profileViewModel.albumSearchText.isEmpty || profileViewModel.isSearchingAlbums {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                        .font(.system(size: 16))
                    TextField("Search for albums...", text: $profileViewModel.albumSearchText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .font(.system(size: 16, design: .rounded))
                }
                .padding(16)
                .background(Color.gray.opacity(0.06))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                )
                .padding(.horizontal, 24)
            }
            
            // Add album button
            if profileViewModel.albumSearchText.isEmpty && !profileViewModel.isSearchingAlbums {
                Button(action: {
                    profileViewModel.albumSearchText = " " // Trigger search
                }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.blue)
                        Text("Add Album")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(8)
                }
                .padding(.horizontal, 24)
            }
            
            // Search results
            if profileViewModel.isSearchingAlbums {
                ProgressView()
                    .padding(.leading, 24)
            } else if !profileViewModel.debouncedAlbumResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profileViewModel.debouncedAlbumResults, id: \.id) { album in
                        let isAlreadyFavorited = profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id })
                        
                        Button(action: { 
                            if !isAlreadyFavorited {
                                selectedAlbum = album
                            }
                        }) {
                            HStack {
                                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color(.systemGray5)
                                }
                                .frame(width: 40, height: 40)
                                .cornerRadius(6)
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(album.title)
                                        .font(.body)
                                        .foregroundColor(.primary)
                                    
                                    if !album.artist.isEmpty {
                                        Text(album.artist)
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                    } else {
                                        Text("Unknown Artist")
                                            .font(.subheadline)
                                            .foregroundColor(.gray)
                                            .italic()
                                    }
                                }
                                Spacer()
                                
                                if isAlreadyFavorited {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                } else {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundColor(.blue)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .disabled(isAlreadyFavorited)
                        .opacity(isAlreadyFavorited ? 0.6 : 1.0)
                    }
                }
                .padding(.horizontal, 24)
            }
            
            // Favorites grid (limited to 6 items)
            if profileViewModel.favoriteAlbums.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "opticaldisc")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite albums yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("Add albums you love to see them here")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                let displayedAlbums = Array(profileViewModel.favoriteAlbums.prefix(6))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(displayedAlbums, id: \.id) { album in
                        CompactFavoriteAlbumCard(
                            album: album,
                            rating: Binding(
                                get: { albumRatings[album.id.uuidString] ?? 0 },
                                set: { newRating in
                                    albumRatings[album.id.uuidString] = newRating
                                    Task {
                                        await profileViewModel.updateAlbumRating(album, rating: newRating)
                                    }
                                }
                            ),
                            profileViewModel: profileViewModel,
                            onTap: { selectedAlbum = album },
                            onDelete: {
                                albumToDelete = album
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .sheet(isPresented: $showAllAlbums) {
            FavoriteAlbumsView(favoriteAlbums: $profileViewModel.favoriteAlbums, 
                              ratings: $albumRatings,
                              profileViewModel: profileViewModel,
                              onSelect: { album in selectedAlbum = album },
                              onDelete: { album in 
                                albumToDelete = album
                                showDeleteConfirmation = true
                              })
        }
        .onAppear {
            loadAlbumRatings()
        }
        .onChange(of: profileViewModel.favoriteAlbums) { _ in
            loadAlbumRatings()
        }
        .onChange(of: albumRatings) { _ in
            // Force view refresh when ratings change
    
        }
        .onChange(of: refreshTrigger) { _ in
            // Refresh ratings when trigger changes

            loadAlbumRatings()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            // Refresh ratings when app comes to foreground
            loadAlbumRatings()
        }
        .onDisappear {
            loadingTask?.cancel()
        }
        .confirmationDialog(
            "Remove from Favorites",
            isPresented: $showDeleteConfirmation,
            presenting: albumToDelete
        ) { album in
            Button("Remove", role: .destructive) {
                Task {
                    await profileViewModel.removeFavoriteAlbum(album)
                    albumToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { 
                albumToDelete = nil
            }
        } message: { album in
            Text("Are you sure you want to remove \"\(album.title)\" from your favorites?")
        }
    }
    
    private func addAlbumToFavorites(_ album: Album) {
        // Check if album is already in favorites
        guard !profileViewModel.favoriteAlbums.contains(where: { $0.id == album.id }) else {
            return
        }
        
        Task {
            await profileViewModel.addFavoriteAlbum(album)
        }
        profileViewModel.albumSearchText = ""
        profileViewModel.debouncedAlbumResults = []
    }
    
    private func loadAlbumRatings() {
        // Cancel any existing loading task
        loadingTask?.cancel()
        
        loadingTask = Task {
            var ratings: [String: Int] = [:]
            
    
            
            for album in profileViewModel.favoriteAlbums {
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                do {
                    if let rating = try await profileViewModel.getAlbumRating(album) {
                        ratings[album.id.uuidString] = rating
    
                    } else {

                    }
                } catch {
                    // Handle error silently, continue with other albums

                    continue
                }
            }
            
            // Only update if task wasn't cancelled
            if !Task.isCancelled {
                await MainActor.run {
        
                    self.albumRatings = ratings
                }
            }
        }
    }
    
    func refreshRatings() {
        loadAlbumRatings()
    }
}

// MARK: - Favorite Artists Section
struct FavoriteArtistsSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Binding var selectedArtist: IdentifiableString?
    @Binding var refreshTrigger: Bool
    @State private var artistRatings: [String: Int] = [:]
    @State private var loadingTask: Task<Void, Never>?
    @State private var artistToDelete: String?
    @State private var showDeleteConfirmation = false
    @State private var showAllArtists = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with See All button
            HStack {
                Text("Artists")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                if !profileViewModel.favoriteArtists.isEmpty && profileViewModel.favoriteArtists.count > 6 {
                    Button("See All") {
                        showAllArtists = true
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 24)
            
            // Search bar (only when adding new artists)
            if !profileViewModel.artistSearchText.isEmpty || profileViewModel.isSearchingArtists {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                        .font(.system(size: 16))
                    TextField("Search for artists...", text: $profileViewModel.artistSearchText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .font(.system(size: 16, design: .rounded))
                }
                .padding(16)
                .background(Color.gray.opacity(0.06))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                )
                .padding(.horizontal, 24)
            }
            
            // Add artist button
            if profileViewModel.artistSearchText.isEmpty && !profileViewModel.isSearchingArtists {
                Button(action: {
                    profileViewModel.artistSearchText = " " // Trigger search
                }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.blue)
                        Text("Add Artist")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(8)
                }
                .padding(.horizontal, 24)
            }
            
            // Search results
            if profileViewModel.isSearchingArtists {
                ProgressView()
                    .padding(.leading, 24)
            } else if !profileViewModel.debouncedArtistResults.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(profileViewModel.debouncedArtistResults, id: \.self) { artist in
                        let isAlreadyFavorited = profileViewModel.favoriteArtists.contains(artist)
                        
                        Button(action: { 
                            if !isAlreadyFavorited {
                                selectedArtist = IdentifiableString(artist)
                            }
                        }) {
                            HStack {
                                Image(systemName: "person.2.fill")
                                    .foregroundColor(.gray)
                                    .frame(width: 40, height: 40)
                                
                                Text(artist)
                                    .font(.body)
                                    .foregroundColor(.primary)
                                Spacer()
                                
                                if isAlreadyFavorited {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                } else {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundColor(.blue)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .disabled(isAlreadyFavorited)
                        .opacity(isAlreadyFavorited ? 0.6 : 1.0)
                    }
                }
                .padding(.horizontal, 24)
            }
            
            // Favorites grid (limited to 6 items)
            if profileViewModel.favoriteArtists.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No favorite artists yet")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    Text("Add artists you love to see them here")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            } else {
                let displayedArtists = Array(profileViewModel.favoriteArtists.prefix(6))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                    ForEach(displayedArtists, id: \.self) { artist in
                        CompactFavoriteArtistCard(
                            artist: artist,
                            rating: Binding(
                                get: { artistRatings[artist] ?? 0 },
                                set: { newRating in
                                    artistRatings[artist] = newRating
                                    Task {
                                        await profileViewModel.updateArtistRating(artist, rating: newRating)
                                    }
                                }
                            ),
                            profileViewModel: profileViewModel,
                            onTap: { selectedArtist = IdentifiableString(artist) },
                            onDelete: {
                                artistToDelete = artist
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .sheet(isPresented: $showAllArtists) {
            FavoriteArtistsView(favoriteArtists: $profileViewModel.favoriteArtists, 
                               ratings: $artistRatings,
                               profileViewModel: profileViewModel,
                               onSelect: { artist in selectedArtist = IdentifiableString(artist) },
                               onDelete: { artist in 
                                 artistToDelete = artist
                                 showDeleteConfirmation = true
                               })
        }
        .onAppear {
            loadArtistRatings()
        }
        .onChange(of: profileViewModel.favoriteArtists) { _ in
            loadArtistRatings()
        }
        .onChange(of: artistRatings) { _ in
            // Force view refresh when ratings change
    
        }
        .onChange(of: refreshTrigger) { _ in
            // Refresh ratings when trigger changes
            print("[DEBUG] FavoritesView: Refresh trigger fired for artists")
            loadArtistRatings()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            // Refresh ratings when app comes to foreground
            loadArtistRatings()
        }
        .onDisappear {
            loadingTask?.cancel()
        }
        .confirmationDialog(
            "Remove from Favorites",
            isPresented: $showDeleteConfirmation,
            presenting: artistToDelete
        ) { artist in
            Button("Remove", role: .destructive) {
                Task {
                    await profileViewModel.removeFavoriteArtist(artist)
                    artistToDelete = nil
                }
            }
            Button("Cancel", role: .cancel) { 
                artistToDelete = nil
            }
        } message: { artist in
            Text("Are you sure you want to remove \"\(artist)\" from your favorites?")
        }
    }
    
    private func addArtistToFavorites(_ artist: String) {
        // Check if artist is already in favorites
        guard !profileViewModel.favoriteArtists.contains(artist) else {
            return
        }
        
        Task {
            await profileViewModel.addFavoriteArtist(artist)
        }
        profileViewModel.artistSearchText = ""
        profileViewModel.debouncedArtistResults = []
    }
    
    private func loadArtistRatings() {
        // Cancel any existing loading task
        loadingTask?.cancel()
        
        loadingTask = Task {
            var ratings: [String: Int] = [:]
            
            print("Loading ratings for \(profileViewModel.favoriteArtists.count) favorite artists")
            
            for artist in profileViewModel.favoriteArtists {
                // Check if task was cancelled
                if Task.isCancelled { return }
                
                do {
                    if let rating = try await profileViewModel.getArtistRating(artist) {
                        ratings[artist] = rating
                        print("Loaded rating \(rating) for artist: \(artist)")
                    } else {
                        print("No rating found for artist: \(artist)")
                    }
                } catch {
                    // Handle error silently, continue with other artists
                    print("Error loading rating for artist \(artist): \(error)")
                    continue
                }
            }
            
            // Only update if task wasn't cancelled
            if !Task.isCancelled {
                await MainActor.run {
                    print("Updating artistRatings with \(ratings.count) ratings: \(ratings)")
                    self.artistRatings = ratings
                }
            }
        }
    }
    
    func refreshRatings() {
        loadArtistRatings()
    }
}

// MARK: - Card Components
struct FavoriteSongCard: View {
    let song: Song
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 6) {
            Button(action: onTap) {
                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.largeTitle)
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 120, height: 120)
                .cornerRadius(12)
            }
            
            VStack(spacing: 2) {
                Text(song.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.black)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                Text(song.artist)
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                
                // Interactive rating stars - moved closer
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { star in
                        Button(action: {
                            let newRating = star == rating ? 0 : star
                            rating = newRating
                        }) {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 12))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            if let onDelete = onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        }
    }
}

struct FavoriteAlbumCard: View {
    let album: Album
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 6) {
            Button(action: onTap) {
                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.largeTitle)
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 120, height: 120)
                .cornerRadius(12)
            }
            
            VStack(spacing: 2) {
                Text(album.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.black)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                Text(album.artist)
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                
                // Interactive rating stars - moved closer
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { star in
                        Button(action: {
                            let newRating = star == rating ? 0 : star
                            rating = newRating
                        }) {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 12))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            if let onDelete = onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        }
    }
}

struct FavoriteArtistCard: View {
    let artist: String
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 6) {
            Button(action: onTap) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray5))
                    .frame(width: 120, height: 120)
                    .overlay(
                        Image(systemName: "person.2.fill")
                            .font(.largeTitle)
                            .foregroundColor(.gray)
                    )
            }
            
            VStack(spacing: 2) {
                Text(artist)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.black)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                // Interactive rating stars - moved closer
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { star in
                        Button(action: {
                            let newRating = star == rating ? 0 : star
                            rating = newRating
                        }) {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 12))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            if let onDelete = onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        }
    }
}

// MARK: - Compact Card Components (for profile page)
struct CompactFavoriteSongCard: View {
    let song: Song
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 6) {
            Button(action: onTap) {
                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.title2)
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 100, height: 100)
                .cornerRadius(12)
            }
            
            VStack(spacing: 4) {
                Text(song.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.black)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                Text(song.artist)
                    .font(.system(size: 10))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                
                // Rating stars
                if rating > 0 {
                    HStack(spacing: 1) {
                        ForEach(1...5, id: \.self) { star in
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 10))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            if let onDelete = onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        }
    }
}

struct CompactFavoriteAlbumCard: View {
    let album: Album
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 6) {
            Button(action: onTap) {
                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.title2)
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 100, height: 100)
                .cornerRadius(12)
            }
            
            VStack(spacing: 4) {
                Text(album.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.black)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                Text(album.artist)
                    .font(.system(size: 10))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                
                // Rating stars
                if rating > 0 {
                    HStack(spacing: 1) {
                        ForEach(1...5, id: \.self) { star in
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 10))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            if let onDelete = onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        }
    }
}

struct CompactFavoriteArtistCard: View {
    let artist: String
    @Binding var rating: Int
    let profileViewModel: ProfileViewModel
    let onTap: () -> Void
    let onDelete: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 6) {
            Button(action: onTap) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray5))
                    .frame(width: 100, height: 100)
                    .overlay(
                        Image(systemName: "person.2.fill")
                            .font(.title2)
                            .foregroundColor(.gray)
                    )
            }
            
            VStack(spacing: 4) {
                Text(artist)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.black)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                
                // Rating stars
                if rating > 0 {
                    HStack(spacing: 1) {
                        ForEach(1...5, id: \.self) { star in
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 10))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            if let onDelete = onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label("Remove from Favorites", systemImage: "heart.slash")
                }
            }
        }
    }
}

