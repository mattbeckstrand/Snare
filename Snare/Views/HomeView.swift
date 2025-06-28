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
    @Published var isRefreshing = false
    @Published var error: String?
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var isSyncing = false
    @Published var currentUserID: String = ""
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private var cancellables = Set<AnyCancellable>()
    
    private let recentlyPlayedKey = "recentlyPlayedCache"
    
    init() {
        loadRecentlyPlayedCache()
        Task {
            await checkAppleMusicAuthStatus()
            await loadCurrentUser()
        }
    }
    
    func loadRecentlyPlayedCache() {
        if let data = UserDefaults.standard.data(forKey: recentlyPlayedKey),
           let songs = try? JSONDecoder().decode([Song].self, from: data) {
            self.recentlyPlayed = songs
        }
    }
    
    func saveRecentlyPlayedCache(_ songs: [Song]) {
        if let data = try? JSONEncoder().encode(songs) {
            UserDefaults.standard.set(data, forKey: recentlyPlayedKey)
        }
    }
    
    func loadCurrentUser() async {
        do {
            let userId = try await ProfileService.shared.getCurrentUserId()
            await MainActor.run {
                self.currentUserID = userId.uuidString
            }
        } catch {
            await MainActor.run {
                self.currentUserID = ""
            }
        }
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await appleMusicService.authService.getCurrentAuthStatus()
        if appleMusicAuthStatus == .authorized {
            await refreshRecentlyPlayedInBackground()
        }
    }
    
    func refreshRecentlyPlayedInBackground() async {
        isRefreshing = true
        error = nil
        do {
            let songs = try await appleMusicService.getRecentlyPlayed(limit: 20)
            await MainActor.run {
                self.recentlyPlayed = songs
                self.saveRecentlyPlayedCache(songs)
                self.isRefreshing = false
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch recently played music from Apple Music. \(error.localizedDescription)"
                self.isRefreshing = false
            }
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
        let status = await appleMusicService.authService.requestAuthorization()
        if status == .authorized {
            appleMusicAuthStatus = .authorized
            await refreshRecentlyPlayedInBackground()
        } else {
            self.error = "Apple Music authorization was not granted."
            appleMusicAuthStatus = .notAuthorized
        }
    }
    
    func refreshAll() async {
        isSyncing = true
        await fetchFriendsActivity()
        await refreshRecentlyPlayedInBackground()
        isSyncing = false
    }
}

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @State private var showMyActivitySheet = false
    @State private var includeMyActivity = true
    @State private var showingAuthAlert = false
    @State private var showProfileEdit = false
    @State private var scrollOffset: CGFloat = 0
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Header with greeting
                        headerSection
                            .offset(y: -scrollOffset * 0.3)
                        
                        // Syncing indicator
                        if viewModel.isSyncing {
                            syncingIndicator
                        }
                        
                        // Main content
                        content
                            .padding(.top, 20)
                    }
                }
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    scrollOffset = value
                }
                .refreshable {
                    await viewModel.refreshAll()
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                Task {
                    await viewModel.checkAppleMusicAuthStatus()
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
    
    private var headerSection: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greetingMessage)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Discover what's playing")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Button(action: {
                    showProfileEdit = true
                }) {
                    Image(systemName: "person.circle")
                        .font(.system(size: 28))
                        .foregroundColor(.black)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
        }
        .background(Color.white)
    }
    
    private var syncingIndicator: some View {
        HStack(spacing: 12) {
            LoadingView()
                .scaleEffect(0.7)
            
            Text("Syncing your music...")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                )
        )
        .padding(.horizontal, 20)
        .transition(.scale.combined(with: .opacity))
    }
    
    private var greetingMessage: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 0..<12:
            return "Good morning"
        case 12..<17:
            return "Good afternoon"
        default:
            return "Good evening"
        }
    }
    
    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 32) {
            // Recently Played Section
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Recently Played")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Spacer()
                    
                    Button(action: {
                        // Navigate to full list
                    }) {
                        Text("View All")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 20)
                
                if viewModel.recentlyPlayed.isEmpty {
                    EmptyMusicStateView(
                        icon: "music.note",
                        title: "No Recent Activity",
                        subtitle: "Start listening to see your music here"
                    )
                    .padding(.horizontal, 20)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 16) {
                            ForEach(viewModel.recentlyPlayed) { song in
                                SongCard(song: song, width: 160, height: 160)
                                    .padding(.vertical, 4)
                            }
                        }
                        .padding(.horizontal)
                    }
                    if viewModel.isRefreshing {
                        HStack {
                            Spacer()
                            ProgressView().scaleEffect(0.7)
                            Spacer()
                        }
                    }
                }
            }
            // Friends' Activity Section
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Friends' Activity")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Spacer()
                    
                    Button(action: {
                        Task {
                            await viewModel.fetchFriendsActivity()
                        }
                    }) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 20)
                
                if viewModel.friendsActivity.isEmpty {
                    EmptyFriendsStateView()
                        .padding(.horizontal, 20)
                } else {
                    VStack(spacing: 12) {
                        ForEach(viewModel.friendsActivity.sorted(by: { $0.timestamp > $1.timestamp }).prefix(5)) { activity in
                            EnhancedFriendActivityRow(activity: activity)
                                .padding(.horizontal, 20)
                        }
                        
                        if viewModel.friendsActivity.count > 5 {
                            Button(action: {
                                // Navigate to full activity feed
                            }) {
                                Text("View All Activity")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundColor(.black)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color.gray.opacity(0.1))
                                    )
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(.horizontal, 20)
                        }
                    }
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
                        if let avatarUrl = activity.user?.avatarURL, let url = URL(string: avatarUrl) {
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
                    if let avatarUrl = activity.user?.avatarURL, let url = URL(string: avatarUrl) {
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

// Enhanced Empty State Views
struct EmptyMusicStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))
                .padding(.bottom, 8)
            
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Text(subtitle)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }
}

struct EmptyFriendsStateView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "person.2.circle")
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))
            
            VStack(spacing: 8) {
                Text("No Friend Activity")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Text("Find friends to see what they're listening to")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }
            
            Button(action: {
                // Navigate to discover/friends
            }) {
                Text("Find Friends")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 20)
                    .background(Color.black)
                    .cornerRadius(8)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }
}

// Enhanced Friend Activity Row
struct EnhancedFriendActivityRow: View {
    let activity: ListeningHistory
    @State private var isLiked = false
    
    private func timeAgo(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // User avatar
            Button(action: {
                // Navigate to user profile
            }) {
                if let avatarUrl = activity.user?.avatarURL, let url = URL(string: avatarUrl) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Circle()
                            .fill(Color.gray.opacity(0.2))
                            .overlay(
                                Image(systemName: "person.fill")
                                    .font(.system(size: 16))
                                    .foregroundColor(.gray.opacity(0.6))
                            )
                    }
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                } else {
                    Circle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 40, height: 40)
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.system(size: 16))
                                .foregroundColor(.gray.opacity(0.6))
                        )
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            // Song artwork
            if let song = activity.song {
                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 16))
                                .foregroundColor(.gray.opacity(0.6))
                        )
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            
            // Activity content
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(activity.user?.displayName ?? "Someone")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("is listening to")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                Text(activity.song?.title ?? "Unknown Song")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                
                HStack {
                    Text("by \(activity.song?.artist ?? "Unknown Artist")")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                    
                    Text("•")
                        .font(.system(size: 13))
                        .foregroundColor(.gray.opacity(0.6))
                    
                    Text(timeAgo(from: activity.timestamp))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
            }
            
            Spacer()
            
            // Like button
            Button(action: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    isLiked.toggle()
                }
            }) {
                Image(systemName: isLiked ? "heart.fill" : "heart")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(isLiked ? .red : .gray)
                    .scaleEffect(isLiked ? 1.2 : 1.0)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 2)
        )
    }
}

// Scroll Offset Preference Key
struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

#Preview {
    HomeView()
        .environmentObject(AuthViewModel())
} 
