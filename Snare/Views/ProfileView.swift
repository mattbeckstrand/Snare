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
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var showMusicHistory: Bool = false
    @State private var songSearchText: String = ""
    @State private var songSearchResults: [Song] = []
    @State private var isSearchingSongs: Bool = false
    @State private var songSearchCancellable: AnyCancellable? = nil
    @State private var favoriteSongs: [Song] = []
    @State private var showFavoriteSongs: Bool = false
    @State private var selectedSong: Song? = nil
    @State private var showSongDetail: Bool = false
    @State private var showFavoriteAlbums: Bool = false
    @State private var selectedAlbum: Album? = nil
    @State private var showAlbumDetail: Bool = false
    @State private var showFavoriteArtists: Bool = false
    @State private var selectedArtist: IdentifiableString? = nil
    @State private var showArtistDetail: Bool = false
    @State private var favoriteAlbums: [Album] = []
    @State private var favoriteArtists: [String] = []
    @State private var albumSearchText: String = ""
    @State private var albumSearchResults: [Album] = []
    @State private var isSearchingAlbums: Bool = false
    @State private var albumSearchCancellable: AnyCancellable? = nil
    @State private var artistSearchText: String = ""
    @State private var artistSearchResults: [String] = []
    @State private var isSearchingArtists: Bool = false
    @State private var artistSearchCancellable: AnyCancellable? = nil
    @State private var showEditProfile: Bool = false
    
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
        ScrollView {
            VStack(spacing: 0) {
                // Top section
                profileHeader
                Divider().padding(.vertical, 16)
                
                // Favorites tabs
                favoritesTabs
                Divider().padding(.vertical, 16)
                
                // Music History section
                musicHistorySection
                Spacer(minLength: 60)
            }
            .background(Color.white.ignoresSafeArea())
        }
        .sheet(isPresented: $showMusicHistory) {
            NavigationView {
                MusicHistoryView()
            }
        }
        .sheet(isPresented: $showFavoriteSongs) {
            FavoriteSongsView(favoriteSongs: $favoriteSongs, onSelect: { song in selectedSong = song; showSongDetail = true })
        }
        .sheet(item: $selectedSong) { song in
            SongDetailView(
                song: song,
                isOwner: isCurrentUser,
                onDelete: {
                    removeSongFromFavorites(song)
                    selectedSong = nil
                }
            )
        }
        .sheet(isPresented: $showFavoriteAlbums) {
            FavoriteAlbumsView(favoriteAlbums: $favoriteAlbums, onSelect: { album in selectedAlbum = album; showAlbumDetail = true })
        }
        .sheet(item: $selectedAlbum) { album in
            AlbumDetailView(album: album, isOwner: isCurrentUser, onDelete: {
                removeAlbumFromFavorites(album)
                selectedAlbum = nil
            })
        }
        .sheet(isPresented: $showFavoriteArtists) {
            FavoriteArtistsView(favoriteArtists: $favoriteArtists, onSelect: { artist in selectedArtist = IdentifiableString(artist); showArtistDetail = true })
        }
        .sheet(item: $selectedArtist) { identifiable in
            ArtistDetailView(
                artist: identifiable.value,
                isOwner: isCurrentUser,
                onDelete: {
                    removeArtistFromFavorites(identifiable.value)
                    selectedArtist = nil
                }
            )
        }
        .sheet(isPresented: $showEditProfile) {
            ProfileEditView()
        }
    }
    
    // MARK: - Profile Header
    private var profileHeader: some View {
        VStack(spacing: 0) {
            // Avatar, name, username, bio, websites
            VStack(spacing: 12) {
                if let avatarUrl = authViewModel.user?.avatar_url, let url = URL(string: avatarUrl) {
                    AsyncImage(url: url) { image in
                        image.resizable()
                             .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color(white: 0.95)
                    }
                             .frame(width: 100, height: 100)
                             .clipShape(Circle())
                    .overlay(Circle().stroke(Color.gray.opacity(0.2), lineWidth: 2))
                    .shadow(radius: 2)
                } else {
                        Circle()
                            .fill(Color(white: 0.95))
                            .frame(width: 100, height: 100)
                            .overlay(
                            Image(systemName: "person.crop.circle")
                                    .resizable()
                                    .scaledToFit()
                                .frame(width: 70, height: 70)
                                .foregroundColor(.black.opacity(0.15))
                        )
                }
                if let displayName = authViewModel.user?.display_name, !displayName.isEmpty {
                    Text(displayName)
                        .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.black)
                        .padding(.top, 4)
                }
                if let username = authViewModel.user?.username, !username.isEmpty {
                    Text("@" + username)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.gray)
                }
                if let bio = authViewModel.user?.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(size: 15))
                        .foregroundColor(.black)
                        .multilineTextAlignment(.center)
                        .padding(.top, 2)
                }
                if let websites = authViewModel.user?.website_links, !websites.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                            .foregroundColor(.gray)
                        ForEach(websites.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }, id: \.self) { site in
                            let urlString = site.hasPrefix("http") ? site : "https://\(site)"
                            if let url = URL(string: urlString) {
                                Link(site, destination: url)
                                    .foregroundColor(.blue)
                            } else {
                                Text(site).foregroundColor(.black)
                            }
                        }
                    }
                    .font(.system(size: 15))
                    .padding(.top, 2)
                }
            }
            .padding(.top, 32)
            .padding(.bottom, 12)
            
            // Action buttons
            HStack(spacing: 12) {
                Button(action: { showEditProfile = true }) {
                    Text("Edit profile")
                        .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color(white: 0.97))
                        .cornerRadius(8)
                }
                Button(action: { /* share profile */ }) {
                    Text("Share profile")
                        .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color(white: 0.97))
                        .cornerRadius(8)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }
    
    // MARK: - Favorites Tabs
    private var favoritesTabs: some View {
        VStack(spacing: 0) {
            HStack(spacing: 32) {
                ForEach(FavoritesTab.allCases, id: \.self) { tab in
                    Button(action: { selectedFavoritesTab = tab }) {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 22, weight: selectedFavoritesTab == tab ? .bold : .regular))
                                .foregroundColor(selectedFavoritesTab == tab ? .black : .gray)
                            Text(tab.label)
                                .font(.system(size: 14, weight: selectedFavoritesTab == tab ? .semibold : .regular))
                                .foregroundColor(selectedFavoritesTab == tab ? .black : .gray)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            
            // Tab content
            Group {
                switch selectedFavoritesTab {
                case .songs:
                    VStack(alignment: .leading, spacing: 12) {
                        // --- Search bar ---
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(.gray)
                            TextField("Search for songs...", text: $songSearchText)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .onChange(of: songSearchText) { newValue in
                                    print("[DEBUG] songSearchText changed to: \(newValue)")
                                    searchSongs(query: newValue)
                                }
                        }
                        .padding(10)
                        .background(Color(white: 0.97))
                        .cornerRadius(10)
                        .padding(.horizontal, 8)
                        // --- Search results ---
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
                        // --- Favorites grid preview ---
                        if !favoriteSongs.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Your Favorite Songs")
                                        .font(.headline)
                                        .padding(.leading, 8)
                                    Spacer()
                                    if favoriteSongs.count > 6 {
                                        Button("See All") {
                                            showFavoriteSongs = true
                                        }
                                        .font(.subheadline)
                                        .padding(.trailing, 8)
                                    }
                                }
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                    ForEach(favoriteSongs.prefix(6), id: \ .id) { song in
                                        Button(action: { selectedSong = song; showSongDetail = true }) {
                                            if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
                                                AsyncImage(url: url) { image in
                                                    image.resizable().aspectRatio(contentMode: .fill)
                                                } placeholder: {
                                                    Color(.systemGray5)
                                                }
                                                .frame(width: 80, height: 80)
                                                .cornerRadius(10)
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
                    }
                    .padding(.top, 8)
                case .albums:
                    VStack(alignment: .leading, spacing: 12) {
                        // --- Search bar ---
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(.gray)
                            TextField("Search for albums...", text: $albumSearchText)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .onChange(of: albumSearchText) { newValue in
                                    searchAlbums(query: newValue)
                                }
                        }
                        .padding(10)
                        .background(Color(white: 0.97))
                        .cornerRadius(10)
                        .padding(.horizontal, 8)
                        // --- Search results ---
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
                        // --- Favorites grid preview ---
                        if !favoriteAlbums.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Your Favorite Albums")
                                        .font(.headline)
                                        .padding(.leading, 8)
                                    Spacer()
                                    if favoriteAlbums.count > 6 {
                                        Button("See All") {
                                            showFavoriteAlbums = true
                                        }
                                        .font(.subheadline)
                                        .padding(.trailing, 8)
                                    }
                                }
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                    ForEach(favoriteAlbums.prefix(6), id: \ .id) { album in
                                        Button(action: { selectedAlbum = album; showAlbumDetail = true }) {
                                            if let url = URL(string: album.artworkUrl), !album.artworkUrl.isEmpty {
                                                AsyncImage(url: url) { image in
                                                    image.resizable().aspectRatio(contentMode: .fill)
                                                } placeholder: {
                                                    Color(.systemGray5)
                                                }
                                                .frame(width: 80, height: 80)
                                                .cornerRadius(10)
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
                    }
                    .padding(.top, 8)
                    .sheet(isPresented: $showFavoriteAlbums) {
                        FavoriteAlbumsView(favoriteAlbums: $favoriteAlbums, onSelect: { album in selectedAlbum = album; showAlbumDetail = true })
                    }
                    .sheet(item: $selectedAlbum) { album in
                        AlbumDetailView(album: album, isOwner: isCurrentUser, onDelete: {
                            removeAlbumFromFavorites(album)
                            selectedAlbum = nil
                        })
                    }
                case .artists:
                    VStack(alignment: .leading, spacing: 12) {
                        // --- Search bar ---
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(.gray)
                            TextField("Search for artists...", text: $artistSearchText)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .onChange(of: artistSearchText) { newValue in
                                    searchArtists(query: newValue)
                                }
                        }
                        .padding(10)
                        .background(Color(white: 0.97))
                        .cornerRadius(10)
                        .padding(.horizontal, 8)
                        // --- Search results ---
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
                        // --- Favorites grid preview ---
                        if !favoriteArtists.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Your Favorite Artists")
                                        .font(.headline)
                                        .padding(.leading, 8)
                                    Spacer()
                                    if favoriteArtists.count > 6 {
                                        Button("See All") {
                                            showFavoriteArtists = true
                                        }
                                        .font(.subheadline)
                                        .padding(.trailing, 8)
                                    }
                                }
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                    ForEach(favoriteArtists.prefix(6), id: \ .self) { artist in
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
                    }
                    .padding(.top, 8)
                    .sheet(isPresented: $showFavoriteArtists) {
                        FavoriteArtistsView(favoriteArtists: $favoriteArtists, onSelect: { artist in selectedArtist = IdentifiableString(artist); showArtistDetail = true })
                    }
                    .sheet(item: $selectedArtist) { identifiable in
                        ArtistDetailView(
                            artist: identifiable.value,
                            isOwner: isCurrentUser,
                            onDelete: {
                                removeArtistFromFavorites(identifiable.value)
                                selectedArtist = nil
                            }
                        )
                    }
                }
            }
            .padding(.top, 8)
        }
    }
    
    // MARK: - Music History Section
    private var musicHistorySection: some View {
        VStack(spacing: 0) {
            Button(action: {
                showMusicHistory = true
            }) {
                HStack {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 22))
                        .foregroundColor(.black)
                    Text("Music History")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.black)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 18))
                        .foregroundColor(.black)
            }
            .padding()
                .background(Color.white)
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1))
                .padding(.horizontal, 20)
            }
        }
        .padding(.top, 8)
    }
    
    private func searchSongs(query: String) {
        songSearchCancellable?.cancel()
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            songSearchResults = []
            isSearchingSongs = false
            print("[DEBUG] Search query is empty. Clearing results.")
            return
        }
        isSearchingSongs = true
        print("[DEBUG] Starting MusicBrainz search for query: \(query)")
        songSearchCancellable = Just(query)
            .delay(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { q in
                Task {
                    do {
                        let results = try await MusicBrainzService.shared.searchSongs(query: q)
                        print("[DEBUG] MusicBrainz search returned \(results.count) songs for query: \(q)")
                        await MainActor.run {
                            songSearchResults = results
                            isSearchingSongs = false
                        }
                    } catch {
                        print("[DEBUG] MusicBrainz search error for query '\(q)': \(error)")
                        await MainActor.run {
                            songSearchResults = []
                            isSearchingSongs = false
                        }
                    }
                }
            }
    }
    
    private func addSongToFavorites(_ song: Song) {
        if !favoriteSongs.contains(where: { $0.id == song.id }) {
            favoriteSongs.append(song)
        }
        songSearchText = ""
        songSearchResults = []
    }
    
    private func removeSongFromFavorites(_ song: Song) {
        favoriteSongs.removeAll { $0.id == song.id }
    }
    
    private func removeAlbumFromFavorites(_ album: Album) {
        favoriteAlbums.removeAll { $0.id == album.id }
    }
    
    private func removeArtistFromFavorites(_ artist: String) {
        favoriteArtists.removeAll { $0 == artist }
    }
    
    private var isCurrentUser: Bool {
        // If you only show the current user's profile, just return true.
        // If you support viewing other users' profiles, compare IDs here.
        return true
    }
    
    // Add search functions and add-to-favorites for albums and artists
    private func searchAlbums(query: String) {
        albumSearchCancellable?.cancel()
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            albumSearchResults = []
            isSearchingAlbums = false
            return
        }
        isSearchingAlbums = true
        albumSearchCancellable = Just(query)
            .delay(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { q in
                Task {
                    do {
                        let results = try await MusicBrainzAlbumService.shared.searchAlbums(query: q)
                        await MainActor.run {
                            albumSearchResults = results
                            isSearchingAlbums = false
                        }
                    } catch {
                        await MainActor.run {
                            albumSearchResults = []
                            isSearchingAlbums = false
                        }
                    }
                }
            }
    }
    
    private func addAlbumToFavorites(_ album: Album) {
        if !favoriteAlbums.contains(where: { $0.id == album.id }) {
            favoriteAlbums.append(album)
        }
        albumSearchText = ""
        albumSearchResults = []
    }
    
    private func searchArtists(query: String) {
        artistSearchCancellable?.cancel()
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            artistSearchResults = []
            isSearchingArtists = false
            return
        }
        isSearchingArtists = true
        artistSearchCancellable = Just(query)
            .delay(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { q in
                Task {
                    do {
                        let results = try await MusicBrainzArtistService.shared.searchArtists(query: q)
                        await MainActor.run {
                            artistSearchResults = results
                            isSearchingArtists = false
                        }
                    } catch {
                        await MainActor.run {
                            artistSearchResults = []
                            isSearchingArtists = false
                        }
                    }
                }
            }
    }
    
    private func addArtistToFavorites(_ artist: String) {
        if !favoriteArtists.contains(where: { $0 == artist }) {
            favoriteArtists.append(artist)
        }
        artistSearchText = ""
        artistSearchResults = []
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

// MARK: - Music History Modal (Upgraded to MusicHistoryView)
struct MusicHistoryView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var viewModel = MusicHistoryViewModel()
    @Environment(\.presentationMode) var presentationMode
    @State private var selectedInterval: Interval = .allTime
    @State private var showSongsSheet = false
    @State private var showAlbumsSheet = false
    @State private var showArtistsSheet = false
    @State private var isSyncing = false

    enum Interval: String, CaseIterable, Identifiable {
        case allTime = "All Time"
        case thisYear = "This Year"
        case thisMonth = "This Month"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 16) {
            Picker("Interval", selection: $selectedInterval) {
                ForEach(Interval.allCases) { interval in
                    Text(interval.rawValue).tag(interval)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding()
            if isSyncing {
                ProgressView("Syncing music history...")
                    .padding(.bottom, 4)
            }
            if viewModel.isLoading {
                ProgressView("Loading stats...")
                    .padding()
            } else if let error = viewModel.error {
                Text(error).foregroundColor(.red).padding()
            }
            Button("Refresh") {
                viewModel.loadStats(userId: authViewModel.user?.id, interval: selectedInterval)
            }
            .padding(.bottom, 8)
            VStack(spacing: 20) {
                Button(action: { showSongsSheet = true }) {
                    HStack {
                        Image(systemName: "music.note.list").foregroundColor(.black)
                        Text("Top Songs").font(.headline).foregroundColor(.black)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundColor(.black)
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1))
                }
                .sheet(isPresented: $showSongsSheet) {
                    StatsListSheet(title: "Top Songs", items: viewModel.topSongs.map { .song($0) })
                }
                Button(action: { showAlbumsSheet = true }) {
                    HStack {
                        Image(systemName: "opticaldisc").foregroundColor(.black)
                        Text("Top Albums").font(.headline).foregroundColor(.black)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundColor(.black)
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1))
                }
                .sheet(isPresented: $showAlbumsSheet) {
                    StatsListSheet(title: "Top Albums", items: viewModel.topAlbums.map { .album($0) })
                }
                Button(action: { showArtistsSheet = true }) {
                    HStack {
                        Image(systemName: "person.2.fill").foregroundColor(.black)
                        Text("Top Artists").font(.headline).foregroundColor(.black)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundColor(.black)
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1))
                }
                .sheet(isPresented: $showArtistsSheet) {
                    StatsListSheet(title: "Top Artists", items: viewModel.topArtists.map { .artist($0) })
                }
            }
            .padding(.horizontal)
            Spacer()
        }
        .onAppear {
            viewModel.loadStats(userId: authViewModel.user?.id, interval: selectedInterval) // Show cached/last stats immediately
            isSyncing = true
            Task {
                await syncListeningHistory()
                isSyncing = false
                viewModel.loadStats(userId: authViewModel.user?.id, interval: selectedInterval) // Reload after sync
            }
            NotificationCenter.default.addObserver(forName: .listeningHistorySynced, object: nil, queue: .main) { _ in
                viewModel.loadStats(userId: authViewModel.user?.id, interval: selectedInterval)
            }
        }
        .onChange(of: selectedInterval) { newValue in
            viewModel.loadStats(userId: authViewModel.user?.id, interval: newValue)
        }
    }

    private func syncListeningHistory() async {
        do {
            try await ListeningHistoryService.shared.syncAllPlatforms()
        } catch let error as SpotifyError {
            if case .notAuthorized = error {
                await MainActor.run {
                    viewModel.error = "Please connect your Spotify account in Settings."
                }
            } else {
                await MainActor.run {
                    viewModel.error = "Sync failed: \(error.localizedDescription)"
                }
            }
        } catch let error as AppleMusicError {
            if case .notAuthorized = error {
                await MainActor.run {
                    viewModel.error = "Please connect your Apple Music account in Settings."
                }
            } else {
                await MainActor.run {
                    viewModel.error = "Sync failed: \(error.localizedDescription)"
                }
            }
        } catch {
            await MainActor.run {
                viewModel.error = "Sync failed: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - MusicHistoryViewModel (Real Data)
class MusicHistoryViewModel: ObservableObject {
    @Published var isLoading = false
    @Published var error: String? = nil
    @Published var topSongs: [SongWithPlays] = []
    @Published var topAlbums: [AlbumWithPlays] = []
    @Published var topArtists: [ArtistWithPlays] = []

    func loadStats(userId: String?, interval: MusicHistoryView.Interval) {
        print("[MusicHistoryViewModel] loadStats called with userId: \(String(describing: userId)), interval: \(interval)")
        guard let userId = userId else { return }
        isLoading = true
        error = nil
        Task {
            do {
                let (since, limit) = Self.rangeParams(for: interval)
                async let songsRaw = SupabaseService.shared.getTopSongs(userId: userId, since: since, limit: limit)
                async let albumsRaw = SupabaseService.shared.getTopAlbums(userId: userId, since: since, limit: limit)
                async let artistsRaw = SupabaseService.shared.getTopArtists(userId: userId, since: since, limit: limit)
                let (songs, albums, artists) = try await (songsRaw, albumsRaw, artistsRaw)
                await MainActor.run {
                    self.topSongs = songs.map { SongWithPlays(id: $0.id, title: $0.title, artist: $0.artist, album: $0.album, albumArtUrl: $0.albumArtUrl, playCount: $0.playCount) }
                    self.topAlbums = albums.map { AlbumWithPlays(title: $0.title, artist: $0.artist, artworkUrl: $0.artworkUrl, playCount: $0.playCount) }
                    self.topArtists = artists
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }
    
    private static func rangeParams(for interval: MusicHistoryView.Interval) -> (Date?, Int) {
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        switch interval {
        case .allTime:
            return (nil, 20)
        case .thisYear:
            let startOfYear = calendar.date(from: calendar.dateComponents([.year], from: now))!
            return (startOfYear, 20)
        case .thisMonth:
            let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
            return (startOfMonth, 20)
        }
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
                Text((user.displayName?.isEmpty == false ? user.displayName : user.username) ?? "No Name")
                    .font(.title2)
                    .fontWeight(.bold)
                Text("@\(user.username)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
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

// Dummy AlbumCard for favorite albums
struct AlbumCard: View {
    let album: Album
    var body: some View {
        HStack {
            AsyncImage(url: URL(string: album.artworkUrl)) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray.opacity(0.2)
            }
            .frame(width: 48, height: 48)
            .cornerRadius(8)
            VStack(alignment: .leading) {
                Text(album.title)
                    .font(.headline)
                Text(album.artist)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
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

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
} 
