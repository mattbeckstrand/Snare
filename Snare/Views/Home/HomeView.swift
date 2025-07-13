import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var scrollOffset: CGFloat = 0
    @State private var selectedProfileId: String? = nil
    @State private var selectedFeedItem: FeedItem? = nil
    @State private var selectedSongForPreview: Song? = nil
    @State private var showSongReviews = false
    @State private var startingSong: Song? = nil
    @StateObject private var followingMusicVM = FollowingMusicViewModel()
    
    @State private var selectedReviewItem: FeedItem? = nil
    @State private var selectedSongForReview: Song? = nil
    @State private var showReviewModal = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: String? = nil
    @AppStorage("enableListeningHistory") private var enableListeningHistory = true
    @State private var showingGhostConfirmation = false
    @State private var showDiscoverySheet = false
    @State private var discoveryToShare: (type: String, song: Song?, album: Album?, artist: String?)? = nil
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        headerSection
                            .offset(y: -scrollOffset * 0.05)
                        
                        content
                            .padding(.top, 5)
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
                    await viewModel.refresh(force: true)
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                Task {
                    // This will now only run once
                    await viewModel.loadInitialData()
                    
                    // These can still run every time the view appears
                    await followingMusicVM.loadFollowing()
                    if SyncManager.shared.needsSync {
                        await SyncManager.shared.quickSync()
                    }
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

        .fullScreenCover(isPresented: $showSongReviews) {
            if let song = startingSong {
                NavigationView {
                    SimpleReviewFeed.songReviews(
                        startingWith: song,
                        title: "Song Reviews",
                        onReviewTapped: { review, profile in
                            // Navigate to the review detail view
                            if let profile = profile {
                                selectedReviewItem = .review(review, profile)
                            }
                        },
                        onAlbumArtTapped: { favorite in
                            // Dismiss the sheet and then navigate
                            showSongReviews = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                switch favorite.itemType {
                                case "song":
                                    if let song = favorite.toSong() {
                                        self.selectedSongForDetail = song
                                    }
                                case "album":
                                    if let album = favorite.toAlbum() {
                                        self.selectedAlbumForDetail = album
                                    }
                                case "artist":
                                    if let artistName = favorite.title {
                                        self.selectedArtistForDetail = artistName
                                    }
                                default:
                                    break
                                }
                            }
                        }
                    )
                    .navigationBarHidden(true)
                }
                .navigationViewStyle(StackNavigationViewStyle())
            }
        }

        .sheet(item: $selectedFeedItem) { item in
            PostDetailSheet(feedItem: item)
                .environmentObject(authViewModel)
        }
        // Full review detail view in Reels style
        .fullScreenCover(item: $selectedReviewItem) { item in
            Group {
                if case .review(let review, _) = item {
                    let startingItem: SimpleReviewFeed.StartingItem? = {
                        switch review.itemType {
                        case "song":
                            if let song = review.toSong() { return .song(song) }
                        case "album":
                            if let album = review.toAlbum() { return .album(album) }
                        case "artist":
                            if let artistName = review.title { return .artist(artistName) }
                        default: break
                        }
                        return nil
                    }()
                    SimpleReviewFeed(
                        filter: .all,
                        title: "Reviews",
                        onReviewTapped: { review, profile in
                            // Navigate to the review detail view
                            if let profile = profile {
                                print("Setting selectedReviewItem (from fullScreenCover): review id: \(review.id), profile id: \(profile.id)")
                                selectedReviewItem = .review(review, profile)
                            } else {
                                print("Tapped review (from fullScreenCover) but profile was nil. Review id: \(review.id)")
                            }
                        },
                        onUserTapped: { profile in selectedProfileId = profile.id },
                        onAlbumArtTapped: { favorite in
                            // Dismiss the sheet and then navigate
                            selectedReviewItem = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                switch favorite.itemType {
                                case "song":
                                    if let song = favorite.toSong() {
                                        self.selectedSongForDetail = song
                                    }
                                case "album":
                                    if let album = favorite.toAlbum() {
                                        self.selectedAlbumForDetail = album
                                    }
                                case "artist":
                                    if let artistName = favorite.title {
                                        self.selectedArtistForDetail = artistName
                                    }
                                default:
                                    break
                                }
                            }
                        },
                        startingItem: startingItem // <-- This must match the tapped review!
                    )
                    .environmentObject(authViewModel)
                    .onAppear {
                        print("Presenting fullScreenCover for selectedReviewItem: \(item)")
                    }
                } else {
                    EmptyView()
                }
            }
        }
        .background(
            ZStack {
                NavigationLink(
                    destination: Group {
                        if let song = selectedSongForDetail {
                            NewSongDetailView(song: song)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedSongForDetail != nil },
                        set: { if !$0 { selectedSongForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
                
                NavigationLink(
                    destination: Group {
                        if let album = selectedAlbumForDetail {
                            AlbumDetailView(album: album)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedAlbumForDetail != nil },
                        set: { if !$0 { selectedAlbumForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
                
                NavigationLink(
                    destination: Group {
                        if let artist = selectedArtistForDetail {
                            ArtistDetailView(artistName: artist)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedArtistForDetail != nil },
                        set: { if !$0 { selectedArtistForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
            }
            .hidden()
        )
        // Sheet to show a user's recent 25 plays when their avatar is tapped
        .sheet(item: $followingMusicVM.selectedUser) { profile in
            RecentPlaysSheet(profile: profile, followingMusicVM: followingMusicVM)
                .environmentObject(authViewModel)
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSongForReview {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Refresh the home view after review is added
                        Task {
                            await viewModel.refresh(force: true)
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showDiscoverySheet) {
            if let toShare = discoveryToShare {
                if toShare.type == "song", let song = toShare.song {
                    ShareDiscoverySheet(song: song) {
                        showDiscoverySheet = false
                        Task { await viewModel.refresh(force: true) }
                    }
                } else if toShare.type == "album", let album = toShare.album {
                    ShareDiscoverySheet(album: album) {
                        showDiscoverySheet = false
                        Task { await viewModel.refresh(force: true) }
                    }
                } else if toShare.type == "artist", let artist = toShare.artist {
                    ShareDiscoverySheet(artist: artist) {
                        showDiscoverySheet = false
                        Task { await viewModel.refresh(force: true) }
                    }
                }
            }
        }
    }
    
    private var headerSection: some View {
        HStack {
            Text("Snare")
                .font(.system(size: 32, weight: .bold, design: .serif))
                .foregroundColor(.primary)
                .accessibilityLabel("Anthology")
            Spacer()
            Button {
                if enableListeningHistory {
                    showingGhostConfirmation = true
                } else {
                    enableListeningHistory = true
                }
            } label: {
                Image(systemName: enableListeningHistory ? "eye" : "eye.slash")
                    .foregroundColor(enableListeningHistory ? .accentColor : .gray)
                    .font(.system(size: 24))
            }
            .confirmationDialog("Enable Ghost Mode?", isPresented: $showingGhostConfirmation, titleVisibility: .visible) {
                Button("Yes, go ghost", role: .destructive) {
                    enableListeningHistory = false
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This will stop tracking your listening history. Your existing history remains visible. Turn back on anytime.")
            }
            .accessibilityLabel("Toggle listening history tracking, currently \(enableListeningHistory ? "on" : "off")")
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
                                            ProfileAvatar(avatarUrl: user.avatar_url, size: 70)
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
                    LazyVStack(spacing: 16) {
                        ForEach(viewModel.displayedFollowingActivity) { activity in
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
            VStack {
                Text("DEBUG: All Discoveries")
                    .font(.headline)
                    .foregroundColor(.red)
                ForEach(viewModel.followingActivity) { item in
                    if case .discovery(let discovery, _) = item {
                        Text(discovery.title ?? "No Title")
                            .foregroundColor(.red)
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func followingActivityRow(for activity: FeedItem) -> some View {
        switch activity {
        case .listening:
            // No direct UnifiedReviewView for listening activity, fallback or custom view
            EmptyView()
        case .review(let review, let profile):
            UnifiedReviewView.card(
                favorite: review,
                profile: profile,
                onUserTapped: {
                    selectedProfileId = profile.id
                },
                onCardTapped: {
                    if case .review(let review, _) = activity {
                }
                selectedReviewItem = activity
                },
                onAlbumArtTapped: { favorite in
                    switch favorite.itemType {
                    case "song":
                        if let song = favorite.toSong() {
                            self.selectedSongForDetail = song
                        }
                    case "album":
                        if let album = favorite.toAlbum() {
                            self.selectedAlbumForDetail = album
                        }
                    case "artist":
                        if let artistName = favorite.title {
                            self.selectedArtistForDetail = artistName
                        }
                    default:
                        break
                    }
                }
            )
            .buttonStyle(PlainButtonStyle())
        case .discovery(let discovery, let profile):
            Button {
                selectedFeedItem = activity
            } label: {
                ZStack(alignment: .topTrailing) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.blue)
                            .font(.system(size: 24, weight: .bold))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(discovery.title ?? "Discovery")
                                .font(.headline)
                            if let message = discovery.message, !message.isEmpty {
                                Text(message)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            Text("by \(profile.displayName ?? profile.username ?? "Unknown")")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color.blue.opacity(0.05))
                    .cornerRadius(10)
                    // Discovery pill in top right
                    HStack {
                        Spacer()
                        Text("DISCOVERY")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.blue)
                            .clipShape(Capsule())
                            .padding([.top, .trailing], 8)
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    @ViewBuilder
    private func destinationViewForReview(review: UserFavorite, profile: Profile) -> some View {
        let isOwner = viewModel.currentUserID?.uuidString == review.userId
        
        switch review.itemType {
        case "song":
            if let song = review.toSong() {
                MediaDetailView(
                    mediaType: .song(song),
                    isOwner: isOwner,
                    userFavorite: isOwner ? nil : review,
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
        case "album":
            if let album = review.toAlbum() {
                MediaDetailView(
                    mediaType: .album(album),
                    isOwner: isOwner,
                    userFavorite: isOwner ? nil : review,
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
        case "artist":
            if let artistName = review.artist {
                MediaDetailView(
                    mediaType: .artist(artistName),
                    isOwner: isOwner,
                    userFavorite: isOwner ? nil : review,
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
