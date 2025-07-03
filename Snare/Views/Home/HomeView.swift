import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showMyActivitySheet = false
    @State private var includeMyActivity = true
    @State private var showingAuthAlert = false
    @State private var showProfileEdit = false
    @State private var scrollOffset: CGFloat = 0
    @State private var selectedProfileId: String? = nil
    @State private var selectedSongForPreview: Song? = nil
    @State private var selectedFeedItem: FeedItem? = nil
    @StateObject private var followingMusicVM = FollowingMusicViewModel()
    
    // Selection for full review view
    private struct ReviewSelection: Identifiable {
        let review: UserFavorite
        let profile: Profile
        var id: String { review.id }
    }
    @State private var selectedReview: ReviewSelection? = nil
    @State private var selectedReviewItem: FeedItem? = nil
    
    private var filteredFollowingActivity: [FeedItem] {
        let myIdString = viewModel.currentUserID?.uuidString
        let base = viewModel.displayedFollowingActivity
        if includeMyActivity { return base }

        return base.filter { item in
            guard let myIdString = myIdString else { return true }
            return item.userId != myIdString
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Header with greeting
                        headerSection
                            .offset(y: -scrollOffset * 0.3)
                        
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
                    // Always trigger a lightweight background sync first, so
                    // the feed reflects plays from the last few minutes.
                    await SyncManager.shared.quickSync()
                    await viewModel.refresh()
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                Task {
                    await viewModel.refresh()
                    // Load following list for the new carousel
                    await followingMusicVM.loadFollowing()
                    // Kick off a quick background sync when the Home tab becomes
                    // visible. We guard with `needsSync` so this runs at most
                    // once every 5 minutes, preventing excessive network/API
                    // usage as the user switches tabs.
                    if SyncManager.shared.needsSync {
                        await SyncManager.shared.quickSync()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .refreshHomeFeed)) { _ in
                Task {
                    await viewModel.refresh()
                }
            }
            // Hidden NavigationLink for programmatic profile navigation
            .background(
                NavigationLink(
                    destination: Group {
                        if let profileId = selectedProfileId,
                           let uuid = UUID(uuidString: profileId) {
                            UserProfileView(userID: uuid)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedProfileId != nil },
                        set: { if !$0 { selectedProfileId = nil } }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            )
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $selectedSongForPreview) { song in
            SongPreviewModal(
                song: song,
                isOwner: true,
                isPresented: .constant(true),
                onAddReview: {
                    // Logic is inside the modal
                },
                onViewDetails: {
                    selectedSongForPreview = nil
                    // TODO: Handle navigation to full details
                },
                onShare: {
                    selectedSongForPreview = nil
                },
                onAddToFavorites: {
                    Task {
                        await ProfileViewModel.shared.addFavoriteSong(song)
                    }
                }
            )
        }
        .sheet(item: $selectedFeedItem) { item in
            PostDetailSheet(feedItem: item)
                .environmentObject(authViewModel)
        }
        // Full review detail view in Reels style
        .fullScreenCover(item: $selectedReviewItem) { item in
            ReviewReelView(feedItem: item)
                .environmentObject(authViewModel)
        }
        .sheet(isPresented: $showMyActivitySheet) {
            MyActivitySheet(includeMyActivity: $includeMyActivity)
        }
        // Sheet to show a user's recent 25 plays when their avatar is tapped
        .sheet(item: $followingMusicVM.selectedUser) { profile in
            NavigationView {
                VStack(spacing: 0) {
                    // Header – avatar & name
                    VStack(spacing: 12) {
                        ProfileAvatar.large(avatarUrl: profile.avatar_url)
                        Text(profile.display_name ?? profile.username ?? "User")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .foregroundColor(.primary)
                        Text("Recently Played")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)

                    Divider()

                    // Song list
                    ScrollView {
                        LazyVStack(spacing: 16, pinnedViews: []) {
                            ForEach(followingMusicVM.userHistory) { entry in
                                if let song = entry.song {
                                    SongRow(song: song, timestamp: entry.timestamp, source: nil)
                                        .padding(.horizontal, 20)
                                }
                            }
                        }
                        .padding(.vertical, 24)
                    }
                }
                .background(Color(.systemBackground))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") {
                            followingMusicVM.selectedUser = nil
                        }
                    }
                }
            }
        }
    }
    
    private var headerSection: some View {
        HStack {
            Text("Anthology")
                .font(.system(size: 32, weight: .bold, design: .serif))
                .foregroundColor(.primary)
                .accessibilityLabel("Anthology")
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .background(Color.white)
    }
    
    private var content: some View {
        VStack(spacing: 30) {
            // Recently Played Section
            VStack {
                // Header removed per design request
                Spacer()
                
                if viewModel.isLoading && viewModel.recentlyPlayed.isEmpty {
                    // Silently wait; no spinner to keep UI clean
                    EmptyView()
                } else if let error = viewModel.error, viewModel.recentlyPlayed.isEmpty {
                    VStack {
                        Text(error)
                        if viewModel.appleMusicAuthStatus != .authorized {
                            Button("Authorize Apple Music") {
                                MusicPlatformAuthViewModel.shared.connectAppleMusic()
                            }
                        }
                    }
                } else {
                    // Show a carousel of followed users (including current user)
                    if followingMusicVM.isLoading && followingMusicVM.following.isEmpty {
                        ProgressView()
                            .padding(.top, 8)
                    } else if followingMusicVM.following.isEmpty {
                        Text("Follow people to see their recent plays here!")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundColor(.gray)
                            .padding(.horizontal, 20)
                            .padding(.top, 8)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(followingMusicVM.following) { user in
                                    Button(action: {
                                        Task {
                                            await followingMusicVM.selectUser(user)
                                        }
                                    }) {
                                        VStack {
                                            ProfileAvatar(avatarUrl: user.avatar_url, size: 60)
                                            Text(user.display_name ?? user.username ?? "Unknown")
                                                .font(.caption)
                                                .lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 8)
                        }
                    }
                }
            }
            
            // Following Activity Section
            VStack(alignment: .leading, spacing: 16) {
                if viewModel.isLoading && viewModel.followingActivity.isEmpty {
                    EmptyView()
                } else if let error = viewModel.error, viewModel.followingActivity.isEmpty {
                    Text(error)
                } else if viewModel.followingActivity.isEmpty {
                    Text("No activity yet. Follow some people to see what they're listening to!")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .padding(.horizontal, 20)
                } else {
                    let activities = filteredFollowingActivity
                    LazyVStack(spacing: 16) {
                        ForEach(activities) { activity in
                            followingActivityRow(for: activity)
                                .onAppear {
                                    viewModel.loadMoreFollowingActivityIfNeeded(currentItem: activity)
                                }
                        }
                        // Footer loader when more content exists
                        if viewModel.displayedFollowingActivity.count < viewModel.followingActivity.count {
                            ProgressView()
                                .padding()
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }
    
    @ViewBuilder
    private func followingActivityRow(for activity: FeedItem) -> some View {
        switch activity {
        case .listening(let listeningActivity):
            if let _ = listeningActivity.song, let user = listeningActivity.user {
                PriorityFeedCard(
                    listeningHistory: listeningActivity,
                    onProfileTapped: {
                        selectedProfileId = user.id
                    },
                    onCardTapped: {
                        selectedFeedItem = activity
                    }
                )
                .buttonStyle(PlainButtonStyle())
            } else {
                EmptyView()
            }
        case .review(let review, let profile):
            PriorityFeedCard(
                review: review,
                profile: profile,
                onProfileTapped: {
                    selectedProfileId = profile.id
                },
                onCardTapped: {
                    selectedReviewItem = activity
                }
            )
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    @ViewBuilder
    private func destinationViewForReview(review: UserFavorite, profile: Profile) -> some View {
        let isOwner = viewModel.currentUserID?.uuidString == review.userId
        
        switch review.itemType {
        case "song":
            if isOwner {
                // User's own review - show editable version
                if let song = review.toSong() {
                    SongDetailView(
                        song: song,
                        isOwner: true,
                        onDelete: { /* Handle deletion */ },
                        onUpdate: {
                            Task {
                                await viewModel.loadAllData()
                            }
                        }
                    )
                } else {
                    // Fallback for invalid song data
                    Text("Unable to load song details")
                }
            } else {
                // Other user's review - show read-only version with comments
                if let song = review.toSong() {
                    OtherUserSongDetailView(
                        song: song,
                        userFavorite: review,
                        onDone: { /* No action needed in navigation context */ }
                    )
                } else {
                    Text("Unable to load song details")
                }
            }
        case "album":
            if isOwner {
                if let album = review.toAlbum() {
                    AlbumDetailView(
                        album: album,
                        isOwner: true,
                        onDelete: { /* Handle deletion */ },
                        onUpdate: {
                            Task {
                                await viewModel.loadAllData()
                            }
                        }
                    )
                } else {
                    Text("Unable to load album details")
                }
            } else {
                if let album = review.toAlbum() {
                    OtherUserAlbumDetailView(
                        album: album,
                        userFavorite: review,
                        onDone: { /* No action needed */ }
                    )
                } else {
                    Text("Unable to load album details")
                }
            }
        case "artist":
            if isOwner {
                if let artistName = review.artist {
                    ArtistDetailView(
                        artist: artistName,
                        isOwner: true,
                        onDelete: { /* Handle deletion */ },
                        onUpdate: {
                            Task {
                                await viewModel.loadAllData()
                            }
                        }
                    )
                } else {
                    Text("Unable to load artist details")
                }
            } else {
                if let artistName = review.artist {
                    OtherUserArtistDetailView(
                        artist: artistName,
                        userFavorite: review,
                        onDone: { /* No action needed */ }
                    )
                } else {
                    Text("Unable to load artist details")
                }
            }
        default:
            // Fallback for unknown item types
            Text("Unknown content type")
        }
    }
    
    private var emptyRecentlyPlayedView: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundColor(.gray.opacity(0.6))
            
            Text("No recently played music")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.black)
            
            Text("Play some music on Apple Music or Spotify to see it here.")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.gray.opacity(0.05))
        )
        .padding(.horizontal, 20)
    }
    
    private var greetingMessage: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 6..<12:
            return "Good Morning!"
        case 12..<18:
            return "Good Afternoon!"
        default:
            return "Good Evening!"
        }
    }
}

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
    }
} 
