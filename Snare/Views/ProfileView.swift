import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class ProfileViewModel: ObservableObject {
    @Published var user: User?
    @Published var listeningHistory: [ListeningActivity] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var showingActivitySheet = false
    @Published var userActivities: [ListeningActivity]?
    @Published var platformConnections: [PlatformConnection] = []
    
    private let supabaseService: SupabaseService
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        self.supabaseService = SupabaseService.shared
    }
    
    func fetchUserProfile() async {
        isLoading = true
        error = nil
        
        do {
            let user = try await supabaseService.fetchCurrentUserProfileAsync()
            self.user = user
            await loadListeningHistory(userID: user.id)
        } catch {
            self.error = error.localizedDescription
        }
        self.isLoading = false
    }
    
    private func loadListeningHistory(userID: String) async {
        do {
            let historyEntries = try await supabaseService.fetchUserListeningHistoryAsync(userID: userID)
            await MainActor.run {
                self.listeningHistory = historyEntries.map { entry in
                    ListeningActivity(
                        id: entry.id,
                        userID: entry.userID,
                        song: entry.song,
                        platformID: entry.platformID,
                        timestamp: entry.timestamp,
                        user: entry.user
                    )
                }
            }
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
            }
        }
    }
    
    func signOut() async {
        do {
            try await supabaseService.signOutAsync()
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
            }
        }
    }
    
    func fetchPlatformConnections() async {
        do {
            let connections = try await supabaseService.fetchPlatformConnectionsAsync()
            await MainActor.run {
                self.platformConnections = connections
            }
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
                self.isLoading = false
            }
        }
    }
    
    func showMusicActivity() {
        Task {
            await fetchUserProfile()
            await fetchPlatformConnections()
            await MainActor.run {
                self.userActivities = self.listeningHistory
                self.showingActivitySheet = true
            }
        }
    }
}

struct ProfileView: View {
    @StateObject private var viewModel = ProfileViewModel()
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // Profile Header
                    if let user = viewModel.user {
                        ProfileHeaderView(user: user)
                    }
                    
                    // Recently Played Section
                    if !viewModel.listeningHistory.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Recently Played")
                                .font(.headline)
                                .padding(.leading)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 16) {
                                    ForEach(viewModel.listeningHistory.prefix(10)) { activity in
                                        if let song = activity.song {
                                            SongCard(song: song)
                                        }
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }
                    
                    // Music Activity Button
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
        }
        .task {
            await viewModel.fetchUserProfile()
            await viewModel.fetchPlatformConnections()
        }
    }
}

// Helper Views
struct ProfileHeaderView: View {
    let user: User
    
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
            
            // User Info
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
        }
        .padding()
    }
}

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

@MainActor
class FriendProfileViewModel: ObservableObject {
    @Published var user: User?
    @Published var listeningHistory: [ListeningActivity] = []
    @Published var isLoading = false
    @Published var error: Error?
    
    private let supabaseService: SupabaseService
    
    init(supabaseService: SupabaseService = SupabaseService.shared) {
        self.supabaseService = supabaseService
    }
    
    func loadUserProfile(userID: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                async let profile = supabaseService.fetchUserProfileAsync(userID: userID)
                async let historyEntries = supabaseService.fetchUserListeningHistoryAsync(userID: userID)
                let (userProfile, entries) = try await (profile, historyEntries)
                let activities = entries.map { entry in
                    ListeningActivity(
                        id: entry.id,
                        userID: entry.userID,
                        song: entry.song,
                        platformID: entry.platformID,
                        timestamp: entry.timestamp,
                        user: entry.user
                    )
                }
                self.user = userProfile
                self.listeningHistory = activities
                self.isLoading = false
            } catch {
                self.error = error
                self.isLoading = false
            }
        }
    }
    
    func loadListeningHistory(userID: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                let historyEntries = try await supabaseService.fetchUserListeningHistoryAsync(userID: userID)
                let activities = historyEntries.map { entry in
                    ListeningActivity(
                        id: entry.id,
                        userID: entry.userID,
                        song: entry.song,
                        platformID: entry.platformID,
                        timestamp: entry.timestamp,
                        user: entry.user
                    )
                }
                self.listeningHistory = activities
                self.isLoading = false
            } catch {
                self.error = error
                self.isLoading = false
            }
        }
    }
}

// Simple Friend Profile View that mimics our new minimal design
struct FriendProfileView: View {
    let userID: String
    @StateObject private var viewModel = FriendProfileViewModel()
    @Environment(\.presentationMode) var presentationMode
    @State private var showingMessageView = false
    
    var body: some View {
        ZStack {
            // Background with subtle gradient
            LinearGradient(
                gradient: Gradient(colors: [Color(hex: "F8F8F8"), Color(hex: "F4F4F8")]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            if viewModel.isLoading {
                VStack {
                    ProgressView()
                        .padding()
                    Text("Loading profile...")
                        .foregroundColor(.secondary)
                }
            } else if let error = viewModel.error {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 40))
                        .foregroundColor(.orange)
                    
                    Text("Unable to load profile")
                        .font(.headline)
                    
                    Text(error.localizedDescription)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Button("Retry") {
                        viewModel.loadUserProfile(userID: userID)
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, 12)
                    .background(Color.purple)
                    .foregroundColor(.white)
                    .cornerRadius(25)
                }
                .padding()
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        // User profile header
                        friendProfileHeader
                            .padding(.top, 20)
                        
                        // Recent listens section
                        if !viewModel.listeningHistory.isEmpty {
                            friendRecentListeningSection
                        }
                        
                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal)
                }
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: {
                    // Show options
                }) {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.primary)
                }
            }
        }
        .sheet(isPresented: $showingMessageView) {
            if let user = viewModel.user {
                DirectMessageView(otherUser: user)
            }
        }
        .onAppear {
            viewModel.loadUserProfile(userID: userID)
        }
    }
    
    // Friend profile header with follow/message buttons
    private var friendProfileHeader: some View {
        VStack(spacing: 24) {
            // Profile image
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.8))
                    .frame(width: 120, height: 120)
                    .shadow(color: Color.black.opacity(0.1), radius: 15, x: 0, y: 5)
                
                if let user = viewModel.user, let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.gray.opacity(0.3)
                    }
                    .frame(width: 110, height: 110)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.fill")
                        .resizable()
                        .scaledToFit()
                        .padding(30)
                        .foregroundColor(.gray)
                        .frame(width: 110, height: 110)
                }
            }
            
            // User info
            if let user = viewModel.user {
                VStack(spacing: 8) {
                    Text(user.displayName ?? user.username)
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                    
                    Text("@\(user.username)")
                        .font(.system(size: 16, design: .rounded))
                        .foregroundColor(.secondary)
                    
                    if let bio = user.bio {
                        Text(bio)
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                            .padding(.horizontal, 20)
                    }
                }
            }
            
            // Action buttons
            HStack(spacing: 12) {
                Button(action: {
                    showingMessageView = true
                }) {
                    HStack {
                        Image(systemName: "message.fill")
                        Text("Message")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 25)
                            .fill(Color.purple)
                    )
                    .foregroundColor(.white)
                }
                
                Button(action: {
                    // Add friend action
                }) {
                    HStack {
                        Image(systemName: "person.badge.plus")
                        Text("Follow")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 25)
                            .stroke(Color.purple, lineWidth: 1.5)
                    )
                    .foregroundColor(.purple)
                }
            }
            .padding(.horizontal, 16)
            
            // Simple stats row with minimal design
            HStack(spacing: 40) {
                VStack {
                    Text("\(viewModel.listeningHistory.count)")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text("Listens")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.secondary)
                }
                
                Divider()
                    .frame(height: 30)
                
                VStack {
                    Text("27")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text("Friends")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 30)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.white.opacity(0.7))
                    .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
            )
        }
    }
    
    // Recent listening section with a clean, modern design
    private var friendRecentListeningSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Recently Listened")
                .font(.system(size: 20, weight: .medium, design: .rounded))
                .padding(.leading, 8)
            
            VStack(spacing: 16) {
                ForEach(viewModel.listeningHistory.prefix(5)) { entry in
                    if let song = entry.song {
                        HStack(spacing: 16) {
                            // Album art
                            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color.gray.opacity(0.2)
                            }
                            .frame(width: 60, height: 60)
                            .cornerRadius(12)
                            .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                            
                            // Song details
                            VStack(alignment: .leading, spacing: 4) {
                                Text(song.title)
                                    .font(.system(size: 16, weight: .medium))
                                    .lineLimit(1)
                                
                                Text(song.artist)
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                
                                Text(formatTimeAgo(entry.timestamp))
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            // Play button
                            Button(action: {
                                Task { @MainActor in
                                    // Play song action (replace with your actual playback logic)
                                    // Example: try? await AppleMusicService.shared.playSong(song)
                                }
                            }) {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.purple)
                            }
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.white.opacity(0.7))
                                .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
                        )
                    }
                }
            }
        }
    }
    
    // Helper function for formatting dates
    private func formatTimeAgo(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// Add the modal view for activity list
struct ActivityListView: View {
    let activities: [ListeningActivity]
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