import SwiftUI
import Combine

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
    @StateObject private var viewModel = ProfileViewModel()
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var showingEditProfile = false
    @State private var showingAddFavoriteSong = false
    @State private var showingAddFavoriteAlbum = false
    @State private var editableProfile: EditableProfile?
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // Editable Profile Header
                    if let user = viewModel.user {
                        ProfileHeaderEditableView(user: user, onEdit: {
                            editableProfile = EditableProfile(userID: user.id.uuidString, name: user.displayName ?? user.username, bio: user.bio ?? "", image: nil)
                            showingEditProfile = true
                        })
                    }
                    // Favorites Section
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("Favorite Songs")
                                .font(.headline)
                            Spacer()
                            Button(action: { showingAddFavoriteSong = true }) {
                                Image(systemName: "plus.circle")
                            }
                        }
                        if viewModel.favoriteSongs.isEmpty {
                            Text("No favorite songs yet.")
                                .foregroundColor(.secondary)
                        } else {
                            ForEach(viewModel.favoriteSongs) { song in
                                SongCard(song: song)
                            }
                        }
                        HStack {
                            Text("Favorite Albums")
                                .font(.headline)
                            Spacer()
                            Button(action: { showingAddFavoriteAlbum = true }) {
                                Image(systemName: "plus.circle")
                            }
                        }
                        if viewModel.favoriteAlbums.isEmpty {
                            Text("No favorite albums yet.")
                                .foregroundColor(.secondary)
                        } else {
                            ForEach(viewModel.favoriteAlbums) { album in
                                AlbumCard(album: album)
                            }
                        }
                    }
                    .padding(.horizontal)
                    // My Music Activity Button
                    Button(action: {
                        viewModel.showMusicActivity()
                    }) {
                        HStack {
                            Image(systemName: "music.note.list")
                            Text("My Music Activity")
                                .fontWeight(.medium)
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(Color.purple.opacity(0.1))
                        .cornerRadius(12)
                    }
                    .padding(.horizontal)
                    // Platform Connections
                    if !viewModel.platformConnections.isEmpty {
                        PlatformConnectionsView(connections: viewModel.platformConnections)
                    }
                    // Sign Out Button
                    Button(action: {
                        Task { @MainActor in
                            await authViewModel.signOut()
                        }
                    }) {
                        Text("Sign Out")
                            .foregroundColor(.red)
                            .padding()
                    }
                }
                .padding(.top)
            }
            .navigationTitle("Profile")
            .sheet(isPresented: $viewModel.showingActivitySheet) {
                if let activities = viewModel.userActivities {
                    ActivityListView(activities: activities)
                }
            }
            .sheet(isPresented: $showingEditProfile) {
                if let editable = editableProfile {
                    EditProfileSheet(
                        profile: editable,
                        onSave: { updated in
                            Task {
                                await viewModel.updateProfile(
                                    name: updated.name,
                                    bio: updated.bio,
                                    image: updated.image
                                )
                                showingEditProfile = false
                            }
                        },
                        onCancel: { showingEditProfile = false }
                    )
                }
            }
            .sheet(isPresented: $showingAddFavoriteSong) {
                AddFavoriteSongSheet(onAdd: { song in
                    Task {
                        await viewModel.addFavoriteSong(song)
                        showingAddFavoriteSong = false
                    }
                }, onCancel: { showingAddFavoriteSong = false })
            }
            .sheet(isPresented: $showingAddFavoriteAlbum) {
                AddFavoriteAlbumSheet(
                    onAdd: { album in
                        Task {
                            await viewModel.addFavoriteAlbum(album)
                            showingAddFavoriteAlbum = false
                        }
                    },
                    onCancel: { showingAddFavoriteAlbum = false }
                )
            }
        }
        .task {
            await viewModel.fetchUserProfile()
            await viewModel.fetchPlatformConnections()
        }
    }
}

struct ProfileHeaderEditableView: View {
    let user: User
    let onEdit: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            // Avatar
            if let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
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
                Text(user.displayName ?? user.username)
                    .font(.title2)
                    .fontWeight(.bold)
                if let bio = user.bio {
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
            .sheet(isPresented: $showingImagePicker) {
                // Use your own image picker implementation here
                Text("Image Picker Placeholder")
            }
        }
    }
}

struct AddFavoriteSongSheet: View {
    var onAdd: (Song) async -> Void
    var onCancel: () -> Void
    var body: some View {
        NavigationView {
            Text("Song Search Placeholder")
                .navigationTitle("Add Favorite Song")
                .navigationBarItems(leading: Button("Cancel", action: onCancel))
        }
    }
}

struct AddFavoriteAlbumSheet: View {
    var onAdd: (Album) async -> Void
    var onCancel: () -> Void
    @State private var searchText = ""
    @State private var searchResults: [Album] = []
    @State private var isSearching = false
    
    var body: some View {
        NavigationView {
            List {
                TextField("Search albums...", text: $searchText)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .onChange(of: searchText) { _ in
                    // Implement album search here
                }
                
                if isSearching {
                    ProgressView()
                } else {
                    ForEach(searchResults) { album in
                        Button(action: {
                            Task {
                                await onAdd(album)
                            }
                        }) {
                            AlbumCard(album: album)
                        }
                    }
                }
            }
            .navigationTitle("Add Favorite Album")
            .navigationBarItems(leading: Button("Cancel", action: onCancel))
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