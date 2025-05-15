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

struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var showMusicHistory: Bool = false
    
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
            MusicHistoryModal()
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
                Button(action: { /* edit profile */ }) {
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
            
            // Tab content (placeholder for now)
            Group {
                switch selectedFavoritesTab {
                case .songs:
                    FavoritesGridView(title: "Favorite Songs", items: ["Song 1", "Song 2", "Song 3", "Song 4"]) // Replace with real data
                case .albums:
                    FavoritesGridView(title: "Favorite Albums", items: ["Album 1", "Album 2", "Album 3"]) // Replace with real data
                case .artists:
                    FavoritesGridView(title: "Favorite Artists", items: ["Artist 1", "Artist 2"]) // Replace with real data
                }
            }
            .padding(.top, 8)
        }
    }
    
    // MARK: - Music History Section
    private var musicHistorySection: some View {
        VStack(spacing: 0) {
            Button(action: { showMusicHistory = true }) {
                HStack {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 22))
                        .foregroundColor(.purple)
                    Text("Music History")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.black)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 18))
                        .foregroundColor(.gray)
                }
                .padding()
                .background(Color(white: 0.97))
                .cornerRadius(12)
                .padding(.horizontal, 20)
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

// MARK: - Music History Modal (Placeholder)
struct MusicHistoryModal: View {
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Favorite Songs of the Year")) {
                    ForEach([("Song A", 42), ("Song B", 37), ("Song C", 29)], id: \.0) { song, count in
                        HStack {
                            Text(song)
                            Spacer()
                            Text("\(count) plays")
                                .foregroundColor(.gray)
                                .font(.caption)
                        }
                    }
                }
                Section(header: Text("Favorite Albums of the Year")) {
                    ForEach([("Album X", 120), ("Album Y", 98)], id: \.0) { album, count in
                        HStack {
                            Text(album)
                            Spacer()
                            Text("\(count) plays")
                                .foregroundColor(.gray)
                                .font(.caption)
                        }
                    }
                }
                Section(header: Text("Most Listened Artist")) {
                    HStack {
                        Text("Artist Z")
                        Spacer()
                        Text("201 plays")
                            .foregroundColor(.gray)
                            .font(.caption)
                    }
                }
            }
            .navigationTitle("Music History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        UIApplication.shared.windows.first { $0.isKeyWindow }?.rootViewController?.dismiss(animated: true)
                    }
                }
            }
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