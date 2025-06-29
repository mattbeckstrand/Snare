import SwiftUI
import Combine
import PhotosUI

#if canImport(UIKit)
import UIKit
#endif

struct EditableProfile: Identifiable {
    var id: String { userID }
    var userID: String
    var name: String
    var bio: String
    var image: UIImage?
}

struct IdentifiableString: Identifiable, Equatable {
    let id: String
    var value: String
    init(_ value: String) {
        self.value = value
        self.id = value
    }
}

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var musicPlatformAuthViewModel: MusicPlatformAuthViewModel
    @StateObject private var viewModel = ProfileViewModel()
    
    // State for showing various sheets
    @State private var showMusicHistory: Bool = false
    @State private var showEditProfile: Bool = false
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var showFavoriteSongs: Bool = false
    @State private var showFavoriteAlbums: Bool = false
    @State private var showFavoriteArtists: Bool = false
    @State private var selectedSong: Song? = nil
    @State private var showSongDetail: Bool = false
    @State private var selectedAlbum: Album? = nil
    @State private var showAlbumDetail: Bool = false
    @State private var selectedArtist: IdentifiableString? = nil
    @State private var showArtistDetail: Bool = false
    @State private var showEditProfile: Bool = false
    @State private var showFriendRequests: Bool = false
    @State private var refreshTrigger: Bool = false

    
    enum FavoritesTab: String, CaseIterable {
        case songs, albums, artists
        var icon: String {
            switch self {
            case .songs: return "music.note"
            case .albums: return "opticaldisc"
            case .artists: return "person.2.fill"
            }
        }
        var label: String {
            switch self {
            case .songs: return "Songs"
            case .albums: return "Albums"
            case .artists: return "Artists"
            }
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Clean profile header
                        ProfileHeaderView(showMusicHistory: $showMusicHistory, showEditProfile: $showEditProfile, showFriendRequests: $showFriendRequests)
                        
                        // Music overview cards
                        musicOverviewSection
                            .padding(.vertical, 24)
                        
                        // Favorites section
                        FavoritesView(
                            profileViewModel: profileViewModel,
                            selectedFavoritesTab: $selectedFavoritesTab,
                            selectedSong: $selectedSong,
                            showSongDetail: $showSongDetail,
                            selectedAlbum: $selectedAlbum,
                            showAlbumDetail: $showAlbumDetail,
                            selectedArtist: $selectedArtist,
                            showArtistDetail: $showArtistDetail,
                            refreshTrigger: $refreshTrigger
                        )
                        .padding(.bottom, 32)
                    }
                }
                .refreshable {
                    Task {
                        await profileViewModel.fetchFavorites()
                        await profileViewModel.fetchListeningHistory()
                    }

                }
                .padding(.vertical)
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showMusicHistory) {
            ModernListeningHistoryView()
        }
        .sheet(isPresented: $showFavoriteSongs) {
            FavoriteSongsView(favoriteSongs: $profileViewModel.favoriteSongs, onSelect: { song in selectedSong = song; showSongDetail = true })
        }
        .sheet(item: $selectedSong) { song in
            SongDetailView(
                song: song,
                isOwner: isCurrentUser,
                onDelete: {
                    removeSongFromFavorites(song)
                    selectedSong = nil
                },
                onDone: {
                    // Clear search and close sheet
                    profileViewModel.songSearchText = ""
                    profileViewModel.debouncedSongResults = []
                    selectedSong = nil
                },
                onUpdate: {
                    // Clear search and refresh when review/rating is updated
                    profileViewModel.songSearchText = ""
                    profileViewModel.debouncedSongResults = []
                    Task {
                        // Small delay to ensure database update completes
                        try? await Task.sleep(nanoseconds: 250_000_000) // 0.25 seconds
                        await profileViewModel.fetchFavorites()
                        await MainActor.run {
                            refreshTrigger.toggle()
                        }
                    }
                }
            )
            .onDisappear {
                // Clear search and trigger refresh when song detail sheet is dismissed
                print("[DEBUG] ProfileView: Song detail sheet dismissed, clearing search and triggering refresh")
                profileViewModel.songSearchText = ""
                profileViewModel.debouncedSongResults = []
                Task {
                    // Small delay to ensure database updates complete
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    await MainActor.run {
                        refreshTrigger.toggle()
                    }
                }
            }
        }
        .sheet(isPresented: $showFavoriteAlbums) {
            FavoriteAlbumsView(favoriteAlbums: $profileViewModel.favoriteAlbums, onSelect: { album in selectedAlbum = album; showAlbumDetail = true })
        }
        .sheet(item: $selectedAlbum) { album in
            AlbumDetailView(
                album: album, 
                isOwner: isCurrentUser, 
                onDelete: {
                    removeAlbumFromFavorites(album)
                    selectedAlbum = nil
                },
                onDone: {
                    // Clear search and close sheet
                    profileViewModel.albumSearchText = ""
                    profileViewModel.debouncedAlbumResults = []
                    selectedAlbum = nil
                },
                onUpdate: {
                    // Clear search and refresh when review/rating is updated
                    profileViewModel.albumSearchText = ""
                    profileViewModel.debouncedAlbumResults = []
                    Task {
                        // Small delay to ensure database update completes
                        try? await Task.sleep(nanoseconds: 250_000_000) // 0.25 seconds
                        await profileViewModel.fetchFavorites()
                        await MainActor.run {
                            refreshTrigger.toggle()
                        }
                    }
                }
            )
            .onDisappear {
                // Clear search and trigger refresh when album detail sheet is dismissed
                print("[DEBUG] ProfileView: Album detail sheet dismissed, clearing search and triggering refresh")
                profileViewModel.albumSearchText = ""
                profileViewModel.debouncedAlbumResults = []
                Task {
                    // Small delay to ensure database updates complete
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    await MainActor.run {
                        refreshTrigger.toggle()
                    }
                }
            }
        }
        .sheet(isPresented: $showFavoriteArtists) {
            FavoriteArtistsView(favoriteArtists: $profileViewModel.favoriteArtists, onSelect: { artist in selectedArtist = IdentifiableString(artist); showArtistDetail = true })
        }
        .sheet(item: $selectedArtist) { identifiable in
            ArtistDetailView(
                artist: identifiable.value,
                isOwner: isCurrentUser,
                onDelete: {
                    removeArtistFromFavorites(identifiable.value)
                    selectedArtist = nil
                },
                onDone: {
                    // Clear search and close sheet
                    profileViewModel.artistSearchText = ""
                    profileViewModel.debouncedArtistResults = []
                    selectedArtist = nil
                },
                onUpdate: {
                    // Clear search and refresh when review/rating is updated
                    profileViewModel.artistSearchText = ""
                    profileViewModel.debouncedArtistResults = []
                    Task {
                        // Small delay to ensure database update completes
                        try? await Task.sleep(nanoseconds: 250_000_000) // 0.25 seconds
                        await profileViewModel.fetchFavorites()
                        await MainActor.run {
                            refreshTrigger.toggle()
                        }
                    }
                }
            )
            .onDisappear {
                // Clear search and trigger refresh when artist detail sheet is dismissed
                print("[DEBUG] ProfileView: Artist detail sheet dismissed, clearing search and triggering refresh")
                profileViewModel.artistSearchText = ""
                profileViewModel.debouncedArtistResults = []
                Task {
                    // Small delay to ensure database updates complete
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    await MainActor.run {
                        refreshTrigger.toggle()
                    }
                }
            }
        }
        .sheet(isPresented: $showEditProfile) {
            ProfileEditView()
                .environmentObject(profileViewModel)
                .environmentObject(authViewModel)
        }
        .sheet(isPresented: $showFriendRequests) {
            FriendRequestsView()
        }
        .onAppear {
            print("[Debug] ProfileView: .onAppear triggered.")
            Task {
                if profileViewModel.favoriteSongs.isEmpty &&
                   profileViewModel.favoriteAlbums.isEmpty &&
                   profileViewModel.favoriteArtists.isEmpty {
                    print("[Debug] ProfileView: Fetching favorites.")
                    await profileViewModel.fetchFavorites()
                }
                if profileViewModel.listeningHistory.isEmpty {
                    print("[Debug] ProfileView: Fetching listening history.")
                    await profileViewModel.fetchListeningHistory()
                }

            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            print("[Debug] ProfileView: App entering foreground, refreshing favorites data.")
            Task {
                await profileViewModel.refreshFavoritesData()
            }
        }
    }
    
    // MARK: - Music Overview Section
    private var musicOverviewSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Music Overview")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                Spacer()
            }
            .padding(.horizontal, 20)
            
            HStack(spacing: 16) {
                OverviewCard(
                    title: "Songs",
                    count: viewModel.favoriteSongs.count,
                    icon: "music.note",
                    action: { showFavoriteSongs = true }
                )
                
                OverviewCard(
                    title: "Albums",
                    count: viewModel.favoriteAlbums.count,
                    icon: "opticaldisc",
                    action: { showFavoriteAlbums = true }
                )
                
                OverviewCard(
                    title: "Artists",
                    count: viewModel.favoriteArtists.count,
                    icon: "person.2",
                    action: { showFavoriteArtists = true }
                )
                
                OverviewCard(
                    title: "History",
                    count: viewModel.listeningHistory.count,
                    icon: "clock",
                    action: { showMusicHistory = true }
                )
            }
            .padding(.horizontal, 20)
        }
    }

    
    // MARK: - Favorites Section
    private var favoritesSection: some View {
                                FavoritesView(
                            profileViewModel: profileViewModel,
                            selectedFavoritesTab: $selectedFavoritesTab,
                            selectedSong: $selectedSong,
                            showSongDetail: $showSongDetail,
                            selectedAlbum: $selectedAlbum,
                            showAlbumDetail: $showAlbumDetail,
                            selectedArtist: $selectedArtist,
                            showArtistDetail: $showArtistDetail,
                            refreshTrigger: $refreshTrigger
                        )
    }



// MARK: - ProfileView Extension
private extension ProfileView {
        var isCurrentUser: Bool {
            return authViewModel.user?.id == viewModel.user?.id
        }
        
        func performMusicBrainzSearch(query: String) {
            guard !query.isEmpty else {
                viewModel.debouncedSongResults = []
                return
            }
            
            Task {
                do {
                    let results = try await MusicBrainzService.shared.searchSongs(query: query)
                    await MainActor.run {
                        self.viewModel.debouncedSongResults = results
                    }
                } catch {
                    // Handle search error silently
                }
            }
        }
        
        func addSongToFavorites(_ song: Song) {
            Task {
                await viewModel.addFavoriteSong(song)
            }
            viewModel.songSearchText = ""
            viewModel.debouncedSongResults = []
        }
        
        func removeSongFromFavorites(_ song: Song) {
            Task {
                await viewModel.removeFavoriteSong(song)
            }
        }
        
        func removeAlbumFromFavorites(_ album: Album) {
            Task {
                await viewModel.removeFavoriteAlbum(album)
            }
        }
        
        func removeArtistFromFavorites(_ artist: String) {
            Task {
                await viewModel.removeFavoriteArtist(artist)
            }
        }
        
        // Add search functions and add-to-favorites for albums and artists
        func searchAlbums(query: String) {
            viewModel.isSearchingAlbums = false
            guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                viewModel.debouncedAlbumResults = []
                return
            }
            viewModel.isSearchingAlbums = true
            Task {
                do {
                    let results = try await MusicBrainzAlbumService.shared.searchAlbums(query: query)
                    await MainActor.run {
                        viewModel.debouncedAlbumResults = results
                        viewModel.isSearchingAlbums = false
                    }
                } catch {
                    await MainActor.run {
                        viewModel.debouncedAlbumResults = []
                        viewModel.isSearchingAlbums = false
                    }
                }
            }
        }
        
        func addAlbumToFavorites(_ album: Album) {
            Task {
                await viewModel.addFavoriteAlbum(album)
            }
            viewModel.albumSearchText = ""
            viewModel.debouncedAlbumResults = []
        }
        
        func searchArtists(query: String) {
            viewModel.isSearchingArtists = false
            guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                viewModel.debouncedArtistResults = []
                return
            }
            viewModel.isSearchingArtists = true
            Task {
                do {
                    let results = try await MusicBrainzArtistService.shared.searchArtists(query: query)
                    await MainActor.run {
                        viewModel.debouncedArtistResults = results
                        viewModel.isSearchingArtists = false
                    }
                } catch {
                    await MainActor.run {
                        viewModel.debouncedArtistResults = []
                        viewModel.isSearchingArtists = false
                    }
                }
            }
        }
        
        func addArtistToFavorites(_ artist: String) {
            Task {
                await viewModel.addFavoriteArtist(artist)
            }
            viewModel.artistSearchText = ""
            viewModel.debouncedArtistResults = []
        }
    }

    // MARK: - Favorite Songs Tab View
    struct FavoriteSongsTabView: View {
        @Binding var songSearchText: String
        @Binding var songSearchResults: [Song]
        @Binding var isSearchingSongs: Bool
        @Binding var showFavoriteSongs: Bool
        @Binding var selectedSong: Song?
        @Binding var showSongDetail: Bool
        var profileViewModel: ProfileViewModel
        var addSongToFavorites: (Song) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.gray)
                    TextField("Search for songs...", text: $songSearchText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                .padding(10)
                .background(Color(white: 0.97))
                .cornerRadius(10)
                .padding(.horizontal, 8)
                if isSearchingSongs {
                    ProgressView().padding(.leading, 8)
                } else if !songSearchResults.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(songSearchResults, id: \ .id) { song in
                            Button(action: { addSongToFavorites(song) }) {
                                HStack {
                                    if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
                                        AsyncImage(url: url) { image in
                                            image.resizable().aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Color(.systemGray5)
                                        }
                                        .frame(width: 36, height: 36)
                                        .cornerRadius(6)
                                    }
                                    VStack(alignment: .leading) {
                                        Text(song.title).font(.body).foregroundColor(.primary)
                                        Text(song.artist).font(.caption).foregroundColor(.gray)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundColor(.blue)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
                // 3x3 grid of all favorite songs directly below the search bar/results
                if !profileViewModel.favoriteSongs.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                        ForEach(profileViewModel.favoriteSongs.prefix(9), id: \ .id) { song in
                            Button(action: { selectedSong = song; showSongDetail = true }) {
                                if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
                                    AsyncImage(url: url) { image in
                                        image.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Color(.systemGray5)
                                    }
                                    .frame(width: 80, height: 80)
                                    .cornerRadius(10)
                                    .onAppear {
                                        print("[DEBUG] Song: \(song.title), albumArtUrl: \(song.albumArtUrl)")
                                    }
                                } else {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color(.systemGray5))
                                        .frame(width: 80, height: 80)
                                        .overlay(
                                            Image(systemName: "music.note")
                                                .font(.largeTitle)
                                                .foregroundColor(.gray)
                                        )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Favorite Albums Tab View
    struct FavoriteAlbumsTabView: View {
        @Binding var albumSearchText: String
        @Binding var albumSearchResults: [Album]
        @Binding var isSearchingAlbums: Bool
        @Binding var showFavoriteAlbums: Bool
        @Binding var selectedAlbum: Album?
        @Binding var showAlbumDetail: Bool
        var profileViewModel: ProfileViewModel
        var addAlbumToFavorites: (Album) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.gray)
                    TextField("Search for albums...", text: $albumSearchText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                .padding(10)
                .background(Color(white: 0.97))
                .cornerRadius(10)
                .padding(.horizontal, 8)
                if isSearchingAlbums {
                    ProgressView().padding(.leading, 8)
                } else if !albumSearchResults.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(albumSearchResults, id: \ .id) { album in
                            Button(action: { addAlbumToFavorites(album) }) {
                                HStack {
                                    if let url = URL(string: album.artworkUrl), !album.artworkUrl.isEmpty {
                                        AsyncImage(url: url) { image in
                                            image.resizable().aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Color(.systemGray5)
                                        }
                                        .frame(width: 36, height: 36)
                                        .cornerRadius(6)
                                    }
                                    VStack(alignment: .leading) {
                                        Text(album.title).font(.body).foregroundColor(.primary)
                                        Text(album.artist).font(.caption).foregroundColor(.gray)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundColor(.blue)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
                // 3x3 grid of all favorite albums directly below the search bar/results
                if !profileViewModel.favoriteAlbums.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                        ForEach(profileViewModel.favoriteAlbums.prefix(9), id: \ .id) { album in
                            Button(action: { selectedAlbum = album; showAlbumDetail = true }) {
                                if let url = URL(string: album.artworkUrl), !album.artworkUrl.isEmpty {
                                    AsyncImage(url: url) { image in
                                        image.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Color(.systemGray5)
                                    }
                                    .frame(width: 80, height: 80)
                                    .cornerRadius(10)
                                    .onAppear {
                                        print("[DEBUG] Album: \(album.title), artworkUrl: \(album.artworkUrl)")
                                    }
                                } else {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color(.systemGray5))
                                        .frame(width: 80, height: 80)
                                        .overlay(
                                            Image(systemName: "opticaldisc")
                                                .font(.largeTitle)
                                                .foregroundColor(.gray)
                                        )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Favorite Artists Tab View
    struct FavoriteArtistsTabView: View {
        @Binding var artistSearchText: String
        @Binding var artistSearchResults: [String]
        @Binding var isSearchingArtists: Bool
        @Binding var showFavoriteArtists: Bool
        @Binding var selectedArtist: IdentifiableString?
        @Binding var showArtistDetail: Bool
        var profileViewModel: ProfileViewModel
        var addArtistToFavorites: (String) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.gray)
                    TextField("Search for artists...", text: $artistSearchText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                .padding(10)
                .background(Color(white: 0.97))
                .cornerRadius(10)
                .padding(.horizontal, 8)
                if isSearchingArtists {
                    ProgressView().padding(.leading, 8)
                } else if !artistSearchResults.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(artistSearchResults, id: \ .self) { artist in
                            Button(action: { addArtistToFavorites(artist) }) {
                                HStack {
                                    Image(systemName: "person.2.fill").foregroundColor(.gray)
                                    Text(artist).font(.body).foregroundColor(.primary)
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundColor(.blue)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
                // 3x3 grid of all favorite artists directly below the search bar/results
                if !profileViewModel.favoriteArtists.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                        ForEach(profileViewModel.favoriteArtists.prefix(9), id: \ .self) { artist in
                            Button(action: { selectedArtist = IdentifiableString(artist); showArtistDetail = true }) {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color(.systemGray5))
                                    .frame(width: 80, height: 80)
                                    .overlay(
                                        Image(systemName: "person.2.fill")
                                            .font(.largeTitle)
                                            .foregroundColor(.gray)
                                    )
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Favorites Grid View (Placeholder)
    struct FavoritesGridView: View {
        let title: String
        let items: [String]
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                    .padding(.leading, 8)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                    ForEach(items, id: \.self) { item in
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color(white: 0.95))
                            Text(item)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.black)
                                .multilineTextAlignment(.center)
                                .padding(8)
                        }
                        .frame(height: 70)
                    }
                }
                .padding(.horizontal, 8)
            }
            .padding(.bottom, 8)
        }
    }

    struct ProfileHeaderEditableView: View {
        let user: User
        let onEdit: () -> Void
        var body: some View {
            VStack(spacing: 16) {
                if let avatarUrl = user.avatarUrl, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                    AsyncImage(url: url) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.gray
                    }
                    .frame(width: 100, height: 100)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.circle.fill")
                        .resizable()
                        .frame(width: 100, height: 100)
                        .foregroundColor(.gray)
                }
                VStack(spacing: 4) {
                    if let bio = user.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                }
                Button("Edit Profile", action: onEdit)
                    .font(.subheadline)
                    .padding(.top, 4)
            }
            .padding()
        }
    }

    // Dummy sheets for editing and adding favorites
    struct EditProfileSheet: View {
        @State var profile: EditableProfile
        var onSave: (EditableProfile) async -> Void
        var onCancel: () -> Void
        @State private var showingImagePicker = false
        @State private var selectedPhoto: PhotosPickerItem? = nil
        
        var body: some View {
            NavigationView {
                Form {
                    Section(header: Text("Profile Image")) {
                        Button(action: { showingImagePicker = true }) {
                            if let image = profile.image {
                                Image(uiImage: image)
                                    .resizable()
                                    .frame(width: 80, height: 80)
                                    .clipShape(Circle())
                            } else {
                                Image(systemName: "person.crop.circle")
                                    .resizable()
                                    .frame(width: 80, height: 80)
                                    .foregroundColor(.gray)
                            }
                        }
                        .photosPicker(isPresented: $showingImagePicker, selection: $selectedPhoto, matching: .images)
                        .onChange(of: selectedPhoto) { newItem in
                            if let newItem = newItem {
                                Task {
                                    if let data = try? await newItem.loadTransferable(type: Data.self), let uiImage = UIImage(data: data) {
                                        profile.image = uiImage
                                    }
                                }
                            }
                        }
                    }
                    Section(header: Text("Name")) {
                        TextField("Name", text: $profile.name)
                    }
                    Section(header: Text("Bio")) {
                        TextField("Bio", text: $profile.bio)
                    }
                }
                .navigationTitle("Edit Profile")
                .navigationBarItems(
                    leading: Button("Cancel", action: onCancel),
                    trailing: Button("Save") {
                        Task {
                            await onSave(profile)
                        }
                    }
                )
            }
        }
    }

    struct AddFavoriteSongSheet: View {
        var onAdd: (Song) async -> Void
        var onCancel: () -> Void
        @EnvironmentObject var viewModel: ProfileViewModel
        
        var body: some View {
            NavigationView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.gray)
                            TextField("Search songs...", text: $viewModel.songSearchText)
                                .padding(10)
                                .background(Color(.systemGray6))
                                .cornerRadius(8)
                            Button("Cancel", action: onCancel)
                                .foregroundColor(.black)
                                .padding(.horizontal, 8)
                        }
                        .padding(.horizontal)
                        .padding(.top, 24)
                    }
                    Divider().padding(.bottom, 4)
                    if viewModel.isSearchingSongs {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                            .padding(.top, 24)
                    }
                    if let error = viewModel.searchError {
                        Text(error)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                            .padding(.top, 8)
                    }
                    List {
                        ForEach(viewModel.debouncedSongResults) { song in
                            Button(action: {
                                Task { await onAdd(song) }
                            }) {
                                HStack(spacing: 12) {
                                    if let url = URL(string: song.albumArtUrl) {
                                        AsyncImage(url: url) { image in
                                            image.resizable().aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Color(.systemGray5)
                                        }
                                        .frame(width: 44, height: 44)
                                        .cornerRadius(8)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(song.title)
                                            .font(.body)
                                            .foregroundColor(.primary)
                                        Text(song.artist)
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    .listStyle(PlainListStyle())
                    .padding(.top, 0)
                }
                .background(Color.white.ignoresSafeArea())
                .navigationBarHidden(true)
            }
        }
    }

    struct AddFavoriteAlbumSheet: View {
        var onAdd: (Album) async -> Void
        var onCancel: () -> Void
        @EnvironmentObject var viewModel: ProfileViewModel
        
        var body: some View {
            NavigationView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.gray)
                            TextField("Search albums...", text: $viewModel.albumSearchText)
                                .padding(10)
                                .background(Color(.systemGray6))
                                .cornerRadius(8)
                            Button("Cancel", action: onCancel)
                                .foregroundColor(.black)
                                .padding(.horizontal, 8)
                        }
                        .padding(.horizontal)
                        .padding(.top, 24)
                    }
                    Divider().padding(.bottom, 4)
                    if viewModel.isSearchingAlbums {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                            .padding(.top, 24)
                    }
                    if let error = viewModel.searchError {
                        Text(error)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                            .padding(.top, 8)
                    }
                    List {
                        ForEach(viewModel.debouncedAlbumResults) { album in
                            Button(action: {
                                Task { await onAdd(album) }
                            }) {
                                HStack(spacing: 12) {
                                    if let url = URL(string: album.artworkUrl) {
                                        AsyncImage(url: url) { image in
                                            image.resizable().aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Color(.systemGray5)
                                        }
                                        .frame(width: 44, height: 44)
                                        .cornerRadius(8)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(album.title)
                                            .font(.body)
                                            .foregroundColor(.primary)
                                        Text(album.artist)
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    .listStyle(PlainListStyle())
                    .padding(.top, 0)
                }
                .background(Color.white.ignoresSafeArea())
                .navigationBarHidden(true)
            }
        }
    }

    struct AddFavoriteArtistSheet: View {
        var onAdd: (String) async -> Void
        var onCancel: () -> Void
        @EnvironmentObject var viewModel: ProfileViewModel
        
        var body: some View {
            NavigationView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.gray)
                            TextField("Search artists...", text: $viewModel.artistSearchText)
                                .padding(10)
                                .background(Color(.systemGray6))
                                .cornerRadius(8)
                            Button("Cancel", action: onCancel)
                                .foregroundColor(.black)
                                .padding(.horizontal, 8)
                        }
                        .padding(.horizontal)
                        .padding(.top, 24)
                    }
                    Divider().padding(.bottom, 4)
                    if viewModel.isSearchingArtists {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                            .padding(.top, 24)
                    }
                    if let error = viewModel.searchError {
                        Text(error)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                            .padding(.top, 8)
                    }
                    List {
                        ForEach(viewModel.debouncedArtistResults, id: \.self) { artist in
                            Button(action: {
                                Task { await onAdd(artist) }
                            }) {
                                Text(artist)
                                    .font(.body)
                                    .foregroundColor(.primary)
                                    .padding(.vertical, 8)
                            }
                        }
                    }
                    .listStyle(PlainListStyle())
                    .padding(.top, 0)
                }
                .background(Color.white.ignoresSafeArea())
                .navigationBarHidden(true)
            }
        }
    }

    // Helper Views
    struct PlatformConnectionsView: View {
        let connections: [PlatformConnection]
        
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("Connected Platforms")
                    .font(.headline)
                    .padding(.horizontal)
                
                ForEach(connections) { connection in
                    HStack {
                        if let platform = connection.platform {
                            Image(platform.apiIdentifier == "spotify" ? "spotify_icon" : "apple_music_icon")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 24, height: 24)
                            Text(platform.name)
                                .font(.subheadline)
                        } else {
                            Text("Unknown Platform")
                                .font(.subheadline)
                        }
                        Spacer()
                        if connection.isActive {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                        }
                    }
                    .padding()
                    .background(Color(.systemBackground))
                    .cornerRadius(8)
                    .padding(.horizontal)
                }
            }
        }
    }

    // Add the modal view for activity list
    struct ActivityListView: View {
        let activities: [ListeningHistory]
        var body: some View {
            NavigationView {
                List(activities) { activity in
                    VStack(alignment: .leading) {
                        Text(activity.song?.title ?? "Unknown Song")
                            .font(.headline)
                        Text(activity.song?.artist ?? "Unknown Artist")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Text("Listened at \(activity.timestamp.formatted())")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    .padding(.vertical, 4)
                }
                .navigationTitle("My Music Activity")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    // Enhanced Empty Favorites View
    struct EmptyFavoritesView: View {
        let icon: String
        let title: String
        let subtitle: String
        
        var body: some View {
            VStack(spacing: 20) {
                Image(systemName: icon)
                    .font(.system(size: 44))
                    .foregroundColor(.gray.opacity(0.5))
                
                VStack(spacing: 8) {
                    Text(title)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text(subtitle)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                
                Button(action: {
                    // Navigate to discover
                }) {
                    Text("Discover Music")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 20)
                        .background(Color.black)
                        .cornerRadius(8)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Song Favorites Grid with Reviews
    struct SongFavoritesGridView: View {
        let songs: [Song]
        let profileViewModel: ProfileViewModel
        let onSongTap: (Song) -> Void
        
        @State private var songReviews: [String: String] = [:]
        @State private var isLoadingReviews = false
        
        var body: some View {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
                ForEach(songs) { song in
                    SongCardWithReview(
                        song: song,
                        review: songReviews[song.id.uuidString],
                        width: 140,
                        height: 140
                    )
                    .onTapGesture {
                        onSongTap(song)
                    }
                }
            }
            .onAppear {
                loadSongReviews()
            }
            .onChange(of: songs) { _ in
                loadSongReviews()
            }
        }
        
        private func loadSongReviews() {
            guard !isLoadingReviews else { return }
            
            isLoadingReviews = true
            Task {
                var reviews: [String: String] = [:]
                
                for song in songs {
                    if let review = await profileViewModel.getSongReview(song) {
                        reviews[song.id.uuidString] = review
                    }
                }
                
                await MainActor.run {
                    self.songReviews = reviews
                    self.isLoadingReviews = false
                }
            }
        }
    }

    // MARK: - Album Favorites Grid with Reviews
    struct AlbumFavoritesGridView: View {
        let albums: [Album]
        let profileViewModel: ProfileViewModel
        let onAlbumTap: (Album) -> Void
        
        @State private var albumReviews: [String: String] = [:]
        @State private var isLoadingReviews = false
        
        var body: some View {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 16) {
                ForEach(albums) { album in
                    AlbumCardWithReview(
                        album: album,
                        review: albumReviews[album.id.uuidString],
                        width: 140,
                        height: 140
                    )
                    .onTapGesture {
                        onAlbumTap(album)
                    }
                }
            }
            .onAppear {
                loadAlbumReviews()
            }
            .onChange(of: albums) { _ in
                loadAlbumReviews()
            }
        }
        
        private func loadAlbumReviews() {
            guard !isLoadingReviews else { return }
            
            isLoadingReviews = true
            Task {
                var reviews: [String: String] = [:]
                
                for album in albums {
                    if let review = await profileViewModel.getAlbumReview(album) {
                        reviews[album.id.uuidString] = review
                    }
                }
                
                await MainActor.run {
                    self.albumReviews = reviews
                    self.isLoadingReviews = false
                }
            }
        }
    }

    // MARK: - Modern Listening History Modal
    struct ModernListeningHistoryView: View {
        @StateObject private var viewModel = ProfileViewModel()
        @Environment(\.dismiss) private var dismiss
        @State private var selectedTimeframe: TimeFrame = .week
        
        enum TimeFrame: String, CaseIterable {
            case week = "This Week"
            case month = "This Month"
            case year = "This Year"
            case allTime = "All Time"
        }
        
        var body: some View {
            NavigationView {
                ZStack {
                    Color.white.ignoresSafeArea()
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            // Header stats
                            statsHeader
                                .padding(.top, 20)
                                .padding(.bottom, 30)
                            
                            // Listening history list
                            historyList
                        }
                    }
                }
                .navigationTitle("Your Music")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .foregroundColor(.black)
                    }
                }
            }
            .onAppear {
                Task {
                    await viewModel.fetchListeningHistory()
                }
            }
        }
        
        private var statsHeader: some View {
            VStack(spacing: 24) {
                // Main stat
                VStack(spacing: 8) {
                    Text("\(viewModel.listeningHistory.count)")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Songs Played")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                // Secondary stats
                HStack(spacing: 40) {
                    StatCard(
                        icon: "clock.fill",
                        title: "Hours",
                        value: "\(Int(Double(viewModel.listeningHistory.count) * 3.5 / 60))",
                        subtitle: "Listening time"
                    )
                    
                    StatCard(
                        icon: "heart.fill",
                        title: "Favorites",
                        value: "\(viewModel.favoriteSongs.count)",
                        subtitle: "Loved tracks"
                    )
                    
                    StatCard(
                        icon: "opticaldisc.fill",
                        title: "Albums",
                        value: "\(Set(viewModel.listeningHistory.compactMap { $0.song?.album }).count)",
                        subtitle: "Unique albums"
                    )
                }
            }
            .padding(.horizontal, 20)
        }
        
        private var historyList: some View {
            LazyVStack(spacing: 0) {
                ForEach(Array(viewModel.listeningHistory.enumerated()), id: \.element.id) { index, history in
                    ModernHistoryRow(history: history, rank: index + 1)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                }
            }
        }
    }

    // MARK: - Placeholder Sub-views
    // These are added to resolve compilation errors.
    // You can create proper files for them later.

    struct ProfileBioView: View {
        let profile: Profile
        var body: some View {
            VStack(alignment: .leading) {
                if let bio = profile.bio {
                    Text(bio)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal)
        }
    }

    struct StatCard: View {
        let icon: String
        let title: String
        let value: String
        let subtitle: String
        
        var body: some View {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(.black)
                
                Text(value)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
            }
        }
    }

    struct ModernHistoryRow: View {
        let history: ListeningHistory
        let rank: Int
        
        var body: some View {
            HStack(spacing: 16) {
                // Rank
                Text("\(rank)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.gray)
                    .frame(width: 30, alignment: .leading)
                
                // Album art
                if let song = history.song {
                    AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.gray.opacity(0.2))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 16))
                                    .foregroundColor(.gray)
                            )
                    }
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                
                // Song info
                VStack(alignment: .leading, spacing: 4) {
                    Text(history.song?.title ?? "Unknown Song")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.black)
                        .lineLimit(1)
                    
                    Text(history.song?.artist ?? "Unknown Artist")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .lineLimit(1)
                    
                    Text(history.timestamp.formatted(.relative(presentation: .named)))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.gray.opacity(0.7))
                }
                
                Spacer()
                
                // Play count or action
                Button(action: {
                    // Handle play action
                }) {
                    Image(systemName: "play.circle")
                        .font(.system(size: 24))
                        .foregroundColor(.black.opacity(0.7))
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Supporting Components

    struct OverviewCard: View {
        let title: String
        let count: Int
        let icon: String
        let action: () -> Void
        
        var body: some View {
            Button(action: action) {
                VStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.black)
                    
                    Text("\(count)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text(title)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    #Preview {
        ProfileView()
            .environmentObject(AuthViewModel())
            .environmentObject(MusicPlatformAuthViewModel())
    } 
