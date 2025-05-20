import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class HomeViewModel: ObservableObject, @unchecked Sendable {
    @Published var friendsActivity: [ListeningHistory] = []
    @Published var recentlyPlayed: [Song] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var isSyncing = false
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        Task {
            await checkAppleMusicAuthStatus()
        }
    }
    
    var currentUserID: String {
        supabaseService.currentUser?.id ?? ""
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await appleMusicService.authService.getCurrentAuthStatus()
        if appleMusicAuthStatus == .authorized {
            await fetchRecentlyPlayed()
        }
    }
    
    func fetchFriendsActivity() async {
        isLoading = true
        error = nil
        
        do {
            let historyEntries = try await supabaseService.fetchFriendsListeningActivityAsync()
            await MainActor.run {
                let activities = historyEntries.map { entry in
                    ListeningHistory(
                        id: entry.id,
                        userId: entry.userId,
                        songId: entry.songId,
                        platformId: entry.platformId,
                        timestamp: entry.timestamp,
                        durationSeconds: entry.durationSeconds,
                        importedAt: entry.importedAt,
                        source: entry.source,
                        externalReference: entry.externalReference,
                        user: entry.user,
                        song: entry.song,
                        platform: entry.platform
                    )
                }
                self.friendsActivity = activities
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
                self.isLoading = false
            }
        }
    }
    
    func fetchRecentlyPlayed() async {
        isLoading = true
        error = nil
        do {
            recentlyPlayed = try await appleMusicService.getRecentlyPlayed(limit: 20)
            // Store each song in listening_history
            for song in recentlyPlayed {
                await ListeningHistoryService.shared.storeRecentlyPlayed(song, source: "apple_music")
            }
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
    
    func fetchRecentlyPlayedSpotify() async {
        isLoading = true
        error = nil
        do {
            let spotifySongs = try await SpotifyService.shared.getRecentlyPlayed(limit: 20)
            // Store each song in listening_history
            for song in spotifySongs {
                await ListeningHistoryService.shared.storeRecentlyPlayed(song, source: "spotify")
            }
            recentlyPlayed = spotifySongs
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }
    
    func requestAppleMusicAuth() async {
        appleMusicAuthStatus = .authorizing
        do {
            try await appleMusicService.authService.requestAuthorization()
            appleMusicAuthStatus = .authorized
            await fetchRecentlyPlayed()
        } catch {
            self.error = error.localizedDescription
            appleMusicAuthStatus = .notAuthorized
        }
    }
    
    func refreshAll() async {
        isSyncing = true
        await fetchFriendsActivity()
        await fetchRecentlyPlayed()
        isSyncing = false
    }
}

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @State private var showMyActivitySheet = false
    @State private var includeMyActivity = true
    @State private var showingAuthAlert = false
    @State private var showProfileEdit = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                if viewModel.isSyncing {
                    ProgressView("Syncing...")
                        .padding(.top, 8)
                }
                content
            }
            .onAppear {
                Task {
                    await viewModel.checkAppleMusicAuthStatus()
                }
            }
        }
    }
    
    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Apple Music Authorization Section
            if viewModel.appleMusicAuthStatus != .authorized {
                Section {
                    Button(action: {
                        Task {
                            await viewModel.requestAppleMusicAuth()
                        }
                    }) {
                        HStack {
                            Image(systemName: "music.note")
                            Text("Connect Apple Music")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.purple.opacity(0.1))
                        .cornerRadius(12)
                    }
                    .padding(.horizontal)
                }
            }
            
            // Recently Played Section
            Section(header: Text("Recently Played").font(.headline).padding(.leading)) {
                if viewModel.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding()
                } else if let error = viewModel.error {
                    VStack {
                        Text(error)
                            .foregroundColor(.red)
                            .padding()
                        Button("Try Again") {
                            Task {
                                await viewModel.fetchRecentlyPlayed()
                            }
                        }
                    }
                } else if !viewModel.recentlyPlayed.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 16) {
                            ForEach(viewModel.recentlyPlayed) { song in
                                SongCard(song: song)
                                    .padding(.vertical, 8)
                            }
                        }
                        .padding(.horizontal)
                    }
                } else if viewModel.appleMusicAuthStatus == .authorized {
                    Text("No recently played songs")
                        .foregroundColor(.secondary)
                        .padding()
                }
            }
            // My Recent Activity Section
            if includeMyActivity, let myActivity = viewModel.friendsActivity.filter({ $0.userId == viewModel.currentUserID }) as [ListeningHistory]? {
                if !myActivity.isEmpty {
                    Section(header: Text("Your Recent Activity").font(.headline).padding(.leading)) {
                        Button(action: { showMyActivitySheet = true }) {
                            HStack {
                                Image(systemName: "music.note.list")
                                Text("See All My Activity")
                                    .fontWeight(.medium)
                            }
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity)
                            .background(Color.purple.opacity(0.1))
                            .cornerRadius(12)
                        }
                        .padding(.horizontal)
                        // Show a preview of the most recent 3
                        ForEach(myActivity.prefix(3)) { activity in
                            HomeFeedActivityRow(activity: activity)
                        }
                    }
                }
            }
            // Friends + My Activity Feed
            Section(header: Text("Friends' Activity").font(.headline).padding(.leading)) {
                ForEach(viewModel.friendsActivity.sorted(by: { $0.timestamp > $1.timestamp })) { activity in
                    HomeFeedActivityRow(activity: activity)
                }
            }
        }
        .padding(.top)
    }
}

// Helper row for activity feed
struct HomeFeedActivityRow: View {
    let activity: ListeningHistory
    var body: some View {
        HStack(spacing: 16) {
            if let song = activity.song {
                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.gray.opacity(0.2)
                }
                .frame(width: 48, height: 48)
                .cornerRadius(8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.song?.title ?? "Unknown Song")
                    .font(.headline)
                Text(activity.song?.artist ?? "Unknown Artist")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text("by \(activity.user?.displayName ?? activity.userId) • \(activity.timestamp.formatted())")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            Spacer()
        }
        .padding(.vertical, 6)
        .padding(.horizontal)
    }
}

// Empty state view with Airbnb-style illustrations
struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "music.note.list")
                .resizable()
                .scaledToFit()
                .frame(width: 80, height: 80)
                .foregroundColor(.purple.opacity(0.8))
                .padding()
                .background(
                    Circle()
                        .fill(Color.purple.opacity(0.1))
                        .frame(width: 160, height: 160)
                )
            
            Text("No Friend Activity Yet")
                .font(.title2)
                .fontWeight(.bold)
            
            Text("Find friends to see what they're listening to in real-time")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(.gray)
                .padding(.horizontal, 40)
            
            Button(action: {
                // TODO: Navigate to friend finder
            }) {
                Text("Find Friends")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .padding(.vertical, 16)
                    .padding(.horizontal, 36)
                    .background(
                        LinearGradient(
                            colors: [.purple, Color(hex: "8A2BE2")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            .shadow(color: .purple.opacity(0.3), radius: 15, x: 0, y: 8)
            .padding(.top, 10)
        }
        .padding()
    }
}

// Error view with Airbnb-style design
struct ErrorView: View {
    let error: String
    let retryAction: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .resizable()
                .scaledToFit()
                .frame(width: 50, height: 50)
                .foregroundColor(.orange)
                .padding(.bottom, 10)
            
            Text("Something went wrong")
                .font(.title3)
                .fontWeight(.semibold)
            
            Text(error)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button(action: retryAction) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise")
                    Text("Try Again")
                }
                .font(.headline)
                .fontWeight(.semibold)
                .padding(.vertical, 14)
                .padding(.horizontal, 30)
                .background(Color.purple)
                .foregroundColor(.white)
                .cornerRadius(12)
            }
            .shadow(color: .purple.opacity(0.2), radius: 10, x: 0, y: 5)
        }
        .padding()
    }
}

struct FriendActivityCard: View {
    let activity: ListeningHistory
    @State private var isLiked = false
    @State private var showingMessageView = false
    
    private func timeAgo(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header with user info
            HStack(spacing: 12) {
                // User avatar with navigation to profile
                if let userUUID = UUID(uuidString: activity.userId) {
                    NavigationLink(destination: FriendProfileView(userID: userUUID)) {
                        if let avatarUrl = activity.user?.avatarUrl, let url = URL(string: avatarUrl) {
                            AsyncImage(url: url) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color.gray
                            }
                            .frame(width: 38, height: 38)
                            .clipShape(Circle())
                        } else {
                            Image(systemName: "person.circle.fill")
                                .resizable()
                                .frame(width: 38, height: 38)
                                .foregroundColor(.gray)
                        }
                    }
                } else {
                    if let avatarUrl = activity.user?.avatarUrl, let url = URL(string: avatarUrl) {
                        AsyncImage(url: url) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Color.gray
                        }
                        .frame(width: 38, height: 38)
                        .clipShape(Circle())
                    } else {
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .frame(width: 38, height: 38)
                            .foregroundColor(.gray)
                    }
                }
                
                // Username and timestamp with navigation to profile
                if let userUUID = UUID(uuidString: activity.userId) {
                    NavigationLink(destination: FriendProfileView(userID: userUUID)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(activity.user?.username ?? "Unknown User")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            Text(timeAgo(from: activity.timestamp))
                                .font(.system(size: 13))
                                .foregroundColor(.gray)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(activity.user?.username ?? "Unknown User")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text(timeAgo(from: activity.timestamp))
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                    }
                }
                
                Spacer()
                
                // Message button to start conversation
                Button(action: {
                    showingMessageView = true
                }) {
                    Image(systemName: "message")
                        .font(.system(size: 16))
                        .foregroundColor(.purple)
                }
                .padding(.horizontal, 8)
                .sheet(isPresented: $showingMessageView) {
                    if let user = activity.user {
                        DirectMessageView(otherUser: user)
                    }
                }
                
                // More options button
                Button(action: {
                    // Show options
                }) {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.gray)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            
            // Song card (styled like Instagram post)
            if let song = activity.song {
                VStack(spacing: 0) {
                    // Album art
                    AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.gray.opacity(0.2)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)
                    .clipped()
                    
                    // Song info and actions
                    VStack(spacing: 12) {
                        // Action buttons
                        HStack(spacing: 16) {
                            Button(action: {
                                isLiked.toggle()
                            }) {
                                Image(systemName: isLiked ? "heart.fill" : "heart")
                                    .font(.system(size: 22))
                                    .foregroundColor(isLiked ? .red : .primary)
                            }
                            
                            Button(action: {
                                // Add to playlist
                            }) {
                                Image(systemName: "plus.circle")
                                    .font(.system(size: 22))
                            }
                            
                            Button(action: {
                                // Share song
                            }) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 22))
                            }
                            
                            Spacer()
                            
                            // Platform icon
                            if let platform = activity.platform {
                                Image(platform.apiIdentifier == "spotify" ? "spotify_icon" : "apple_music_icon")
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 24, height: 24)
                            } else {
                                Image("music_note")
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 24, height: 24)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                        
                        // Song details
                        VStack(alignment: .leading, spacing: 4) {
                            Text(song.title)
                                .font(.headline)
                            Text(song.artist)
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                    }
                    .background(Color(UIColor.systemBackground))
                }
                .cornerRadius(12)
                .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
            }
        }
        .padding(.vertical, 8)
    }
}

#Preview {
    HomeView()
        .environmentObject(AuthViewModel())
} 