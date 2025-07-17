import SwiftUI
import Combine
import Foundation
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
    @ObservedObject private var viewModel = ProfileViewModel.shared
    @ObservedObject var homeViewModel: HomeViewModel
    @StateObject private var notificationService = NotificationService.shared
    
    // State for showing various sheets
    @State private var activeSheet: ActiveSheet?
    @State private var selectedFavoritesTab: FavoritesTab = .songs
    @State private var selectedSong: Song?
    @State private var selectedAlbum: Album?
    @State private var selectedArtist: String?
    @State private var refreshTrigger: Bool = false
    @State private var showSongReviews = false
    @State private var showAlbumReviews = false
    @State private var showArtistReviews = false
    @State private var startingSong: Song?
    @State private var startingAlbum: Album?
    @State private var startingArtist: String?
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var pendingSongForDetail: Song? = nil
    @State private var showReviewCreation = false
    @State private var showRepliesSearch = false
    @State private var repliesSearchText = ""

    @State private var showPlaylistSelector = false
    
    // Ratings state for the favorite views
    @State private var songRatings: [UUID: Double] = [:]
    @State private var albumRatings: [String: Double] = [:]
    @State private var artistRatings: [String: Double] = [:]

    // New: Interactive stats tab
    enum ProfileTab: String, CaseIterable {
        case listens = "Listens"
        case reviews = "Reviews"
        case playlists = "Playlists"
        case replies = "Replies"
    }
    @State private var selectedProfileTab: ProfileTab = .listens

    // MARK: - ActiveSheet Enum
    enum ActiveSheet: Identifiable {
        case musicHistory, editProfile, followRequests, followers, following
        case favoriteSongs, favoriteAlbums, favoriteArtists, recentlyPlayed
        
        var id: Self { self }
    }
    
    // Helper: rolling 30-day listens count - use the same logic as ModernListeningHistoryView
    private var rollingListensCount: Int {
        // Use the total listening history count from the database for accuracy
        // Only return the count if listening history has been loaded
        return viewModel.totalListeningHistoryCount
    }
    // Helper: reviews count - use actual user favorites count
    private var reviewsCount: Int {
        return viewModel.userFavorites.count
    }

    
    // Helper: tab number - only show numbers when data is properly loaded
    private func tabNumber(for tab: ProfileTab) -> String {
        // Don't show numbers until data is properly loaded
        if viewModel.isLoading || (viewModel.user == nil && viewModel.listeningHistory.isEmpty) {
            return "—"
        }
        
        switch tab {
        case .listens:
            // Only show listens count if listening history has been loaded
            if viewModel.listeningHistory.isEmpty && viewModel.totalListeningHistoryCount == 0 {
                return "—"
            }
            return "\(rollingListensCount)"
        case .reviews:
            return "\(reviewsCount)"
        case .playlists:
            // Show count of selected playlists, not all available playlists
            let selectedPlaylistIds = Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? [])
            return "\(selectedPlaylistIds.count)"
        case .replies:
            // Always show the reply count, even if it's 0 (means no comments yet)
            return "\(viewModel.replyCount)"
        }
    }
    
    // Helper: get connected platforms
    private func getConnectedPlatforms() -> [String] {
        var platforms: [String] = []
        
        // Check platform connections from the view model
        for connection in viewModel.platformConnections {
            if connection.isActive {
                if let platform = connection.platform {
                    platforms.append(platform.name)
                } else {
                    // Fallback based on platform ID if platform object is not loaded
                    if connection.platformId.uuidString == "b715612c-4085-45a6-9894-83c77448d6e5" {
                        platforms.append("Spotify")
                    } else if connection.platformId.uuidString == "245d86e8-4d9a-4e6b-8c6c-551b3830f4af" {
                        platforms.append("Apple Music")
                    }
                }
            }
        }
        
        return platforms
    }
    
    // Helper: get platform logo view
    @ViewBuilder
    private func platformLogo(for platform: String) -> some View {
        switch platform.lowercased() {
        case "apple music":
            Image(systemName: "applelogo")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.black)
        case "spotify":
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.green)
        default:
            HStack(spacing: 4) {
                Image(systemName: "music.note")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.gray)
                Text(platform)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(.gray)
            }
        }
    }
    
    enum FavoritesTab: String, CaseIterable {
        case songs, albums, artists
        var icon: String {
            switch self {
            case .songs: return "music.note"
            case .albums: return "square.stack"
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
                // Completely white background
                Color.white
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header with notification and settings buttons - aligned with profile pic
                    HStack {
                        Spacer()
                        HStack(spacing: 12) {
                            Button(action: {
                                activeSheet = .followRequests
                            }) {
                                ZStack {
                                    Image(systemName: "bell")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(.black)
                                        .frame(width: 32, height: 32)
                                        .background(
                                            Circle()
                                                .fill(Color(.systemGray6))
                                        )
                                    
                                    // Notification badge (red dot)
                                    if notificationService.unreadCount > 0 {
                                        Circle()
                                            .fill(Color.red)
                                            .frame(width: 8, height: 8)
                                            .offset(x: 12, y: -12)
                                    }
                                }
                            }
                            
                            Button(action: {
                                activeSheet = .editProfile
                            }) {
                                Image(systemName: "gearshape")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.black)
                                    .frame(width: 32, height: 32)
                                    .background(
                                        Circle()
                                            .fill(Color(.systemGray6))
                                    )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    }
                    
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            // Clean profile header
                            ProfileHeaderView(
                                viewModel: viewModel,
                                activeSheet: $activeSheet
                            )

                            Spacer().frame(height: 8)

                            // Add Review/Search/Stats button (positioned above stats banner)
                            if selectedProfileTab == .reviews {
                                HStack {
                                    // Followers and Following counts - left aligned
                                    HStack(spacing: 16) {
                                        Button(action: { activeSheet = .followers }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followerCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("followers")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                        
                                        Button(action: { activeSheet = .following }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followingCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("following")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                    
                                    // Connected platforms logos - left aligned
                                    if !getConnectedPlatforms().isEmpty {
                                        HStack(spacing: 8) {
                                            ForEach(getConnectedPlatforms(), id: \.self) { platform in
                                                platformLogo(for: platform)
                                            }
                                        }
                                        .padding(.leading, 12)
                                    }
                                    
                                    Spacer()
                                    
                                    Button(action: { showReviewCreation.toggle() }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: showReviewCreation ? "minus" : "plus")
                                                .font(.system(size: 14, weight: .semibold))
                                            Text(showReviewCreation ? "Cancel" : "Add Review")
                                                .font(.system(size: 14, weight: .semibold))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(Color(hex: "#007AFF"))
                                        )
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 6)
                            } else if selectedProfileTab == .listens {
                                HStack {
                                    // Followers and Following counts - left aligned
                                    HStack(spacing: 16) {
                                        Button(action: { activeSheet = .followers }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followerCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("followers")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                        
                                        Button(action: { activeSheet = .following }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followingCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("following")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                    
                                    // Connected platforms logos - left aligned
                                    if !getConnectedPlatforms().isEmpty {
                                        HStack(spacing: 8) {
                                            ForEach(getConnectedPlatforms(), id: \.self) { platform in
                                                platformLogo(for: platform)
                                            }
                                        }
                                        .padding(.leading, 12)
                                    }
                                    
                                    Spacer()
                                    
                                    Button(action: { activeSheet = .recentlyPlayed }) {
                                        HStack(spacing: 6) {
                                            Text("Recently Listened")
                                                .font(.system(size: 14, weight: .semibold))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(Color(hex: "#007AFF"))
                                        )
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 6)
                            } else if selectedProfileTab == .playlists {
                                HStack {
                                    // Followers and Following counts - left aligned
                                    HStack(spacing: 16) {
                                        Button(action: { activeSheet = .followers }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followerCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("followers")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                        
                                        Button(action: { activeSheet = .following }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followingCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("following")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                    
                                    // Connected platforms logos - left aligned
                                    if !getConnectedPlatforms().isEmpty {
                                        HStack(spacing: 8) {
                                            ForEach(getConnectedPlatforms(), id: \.self) { platform in
                                                platformLogo(for: platform)
                                            }
                                        }
                                        .padding(.leading, 12)
                                    }
                                    
                                    Spacer()
                                    
                                    Button(action: { showPlaylistSelector = true }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "plus")
                                                .font(.system(size: 14, weight: .semibold))
                                            Text("Add Playlists")
                                                .font(.system(size: 14, weight: .semibold))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(Color(hex: "#007AFF"))
                                        )
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 6)
                            } else if selectedProfileTab == .replies {
                                HStack {
                                    // Followers and Following counts - left aligned
                                    HStack(spacing: 16) {
                                        Button(action: { activeSheet = .followers }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followerCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("followers")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                        
                                        Button(action: { activeSheet = .following }) {
                                            HStack(spacing: 4) {
                                                Text("\(viewModel.followingCount)")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(.black)
                                                Text("following")
                                                    .font(.system(size: 12, weight: .regular))
                                                    .foregroundColor(.gray)
                                            }
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                    
                                    // Connected platforms logos - left aligned
                                    if !getConnectedPlatforms().isEmpty {
                                        HStack(spacing: 8) {
                                            ForEach(getConnectedPlatforms(), id: \.self) { platform in
                                                platformLogo(for: platform)
                                            }
                                        }
                                        .padding(.leading, 12)
                                    }
                                    
                                    Spacer()
                                    
                                    Button(action: { showRepliesSearch.toggle() }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: showRepliesSearch ? "xmark" : "magnifyingglass")
                                                .font(.system(size: 14, weight: .semibold))
                                            Text(showRepliesSearch ? "Cancel" : "Search")
                                                .font(.system(size: 14, weight: .semibold))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(Color(hex: "#007AFF"))
                                        )
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 6)
                            }

                            // Interactive stats tab bar with numbers - evenly distributed across full width
                            HStack(spacing: 0) {
                                ForEach(ProfileTab.allCases, id: \.self) { tab in
                                    Button(action: { 
                                        selectedProfileTab = tab
                                        // Refresh reply count when replies tab is selected
                                        if tab == .replies {
                                            Task {
                                                await viewModel.forceRefreshReplyCount()
                                                print("[DEBUG] ProfileView: Refreshed reply count, current value: \(viewModel.replyCount)")
                                            }
                                        }
                                    }) {
                                        VStack(spacing: 1) {
                                            // Show number above label
                                            Text(tabNumber(for: tab))
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundColor(selectedProfileTab == tab ? .black : .gray)
                                            Text(tab.rawValue)
                                                .font(.system(size: 11, weight: selectedProfileTab == tab ? .semibold : .medium))
                                                .foregroundColor(selectedProfileTab == tab ? .black : .gray)
                                            if selectedProfileTab == tab {
                                                Rectangle()
                                                    .fill(Color.blue)
                                                    .frame(height: 2)
                                            } else {
                                                Rectangle()
                                                    .fill(Color.clear)
                                                    .frame(height: 2)
                                            }
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                            .padding(.top, 6)

                            // Search bar for replies
                            if selectedProfileTab == .replies && showRepliesSearch {
                                HStack {
                                    HStack(spacing: 12) {
                                        Image(systemName: "magnifyingglass")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.secondary)
                                        
                                        TextField("Search replies...", text: $repliesSearchText)
                                            .font(.system(size: 16, weight: .medium))
                                            .textFieldStyle(PlainTextFieldStyle())
                                        
                                        if !repliesSearchText.isEmpty {
                                            Button(action: { repliesSearchText = "" }) {
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.system(size: 16, weight: .medium))
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(Color(.systemGray6))
                                    )
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 8)
                            }

                            // Main content for selected tab
                            Group {
                                if selectedProfileTab == .listens {
                                    ListensWrappedView(viewModel: viewModel)
                                        .padding(.top, 8)
                                } else if selectedProfileTab == .reviews {
                                    UnifiedReviewsView(
                                        viewModel: viewModel,
                                        showReviewCreation: $showReviewCreation
                                    )
                                } else if selectedProfileTab == .playlists {
                                    PlaylistsView(viewModel: viewModel)
                                        .padding(.top, 8)
                                } else if selectedProfileTab == .replies {
                                    RepliesView(viewModel: viewModel, searchText: repliesSearchText)
                                        .padding(.top, 8)
                                }
                            }
                        }
                    }
                    .refreshable {
                        Task {
                            await SyncManager.shared.quickSync()
                            // Force refresh all data
                            await viewModel.forceRefreshAll()
                            await viewModel.fetchUserFavorites()
                            await viewModel.fetchReplyCount()
                            await loadAllRatings()
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
            .navigationBarHidden(true)
            .padding(.top, -16) // Move content up more significantly
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            Task {
                await viewModel.fetchData()
                await viewModel.fetchFavorites()
                await viewModel.fetchUserFavorites()
                await viewModel.fetchFollowerInfo()
                await viewModel.fetchReplyCount()
                await viewModel.fetchListeningHistory()
                await viewModel.fetchPlaylists()
                await loadAllRatings()
                // Fetch notifications for badge count
                await notificationService.fetchNotifications()
                // Perform a lightweight sync when the Profile tab appears so
                // the user always sees up-to-date data. The SyncManager's
                // internal 5-minute guard prevents excessive refreshes.
                if SyncManager.shared.needsSync {
                    await SyncManager.shared.quickSync()
                }
            }
        }

        .sheet(item: $activeSheet) { sheet in
            ProfileSheetManager(sheet: sheet,
                                viewModel: viewModel,
                                songRatings: $songRatings,
                                albumRatings: $albumRatings,
                                artistRatings: $artistRatings,
                                selectedSong: $selectedSong,
                                selectedAlbum: $selectedAlbum,
                                selectedArtist: $selectedArtist)
                .environmentObject(authViewModel)
        }
        .sheet(isPresented: $showPlaylistSelector) {
            PlaylistSelectorSheet(
                allPlaylists: viewModel.playlists,
                selectedIds: Set(UserDefaults.standard.stringArray(forKey: "selectedPlaylistIds") ?? []),
                onDone: { newSelection in
                    UserDefaults.standard.set(Array(newSelection), forKey: "selectedPlaylistIds")
                    // Post notification to refresh playlists view
                    NotificationCenter.default.post(name: NSNotification.Name("PlaylistsUpdated"), object: nil)
                    showPlaylistSelector = false
                },
                onCancel: { showPlaylistSelector = false }
            )
        }
        .onChange(of: showPlaylistSelector) { _, isPresented in
            // When playlist selector is dismissed, refresh the view model to update playlists
            if !isPresented {
                Task {
                    await viewModel.fetchPlaylists()
                }
            }
        }
        .fullScreenCover(isPresented: $showSongReviews, onDismiss: {
            if let song = pendingSongForDetail {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    selectedSongForDetail = song
                    pendingSongForDetail = nil
                }
            }
            startingSong = nil
        }) {
            NavigationView {
                if let song = startingSong {
                    SimpleReviewFeed.userSongReviews(
                        userId: authViewModel.user?.id ?? "",
                        startingWith: song,
                        title: "My Song Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showSongReviews = false
                            }
                        }
                    )
                } else {
                    SimpleReviewFeed.userSongReviews(
                        userId: authViewModel.user?.id ?? "",
                        title: "My Song Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showSongReviews = false
                            }
                        }
                    )
                }
            }
        }
        .fullScreenCover(isPresented: $showAlbumReviews, onDismiss: {
            if let song = pendingSongForDetail {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    selectedSongForDetail = song
                    pendingSongForDetail = nil
                }
            }
            startingAlbum = nil
        }) {
            NavigationView {
                if let album = startingAlbum {
                    SimpleReviewFeed.userAlbumReviews(
                        userId: authViewModel.user?.id ?? "",
                        startingWith: album,
                        title: "My Album Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showAlbumReviews = false
                            }
                        }
                    )
                } else {
                    SimpleReviewFeed.userAlbumReviews(
                        userId: authViewModel.user?.id ?? "",
                        title: "My Album Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showAlbumReviews = false
                            }
                        }
                    )
                }
            }
        }
        .fullScreenCover(isPresented: $showArtistReviews, onDismiss: {
            if let song = pendingSongForDetail {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    selectedSongForDetail = song
                    pendingSongForDetail = nil
                }
            }
            startingArtist = nil
        }) {
            NavigationView {
                if let artist = startingArtist {
                    SimpleReviewFeed.userArtistReviews(
                        userId: authViewModel.user?.id ?? "",
                        startingWith: artist,
                        title: "My Artist Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showArtistReviews = false
                            }
                        }
                    )
                } else {
                    SimpleReviewFeed.userArtistReviews(
                        userId: authViewModel.user?.id ?? "",
                        title: "My Artist Reviews",
                        onReviewTapped: { review, profile in handleReviewTap(review: review) },
                        onAlbumArtTapped: { favorite in
                            if favorite.itemType == "song", let song = favorite.toSong() {
                                pendingSongForDetail = song
                                showArtistReviews = false
                            }
                        }
                    )
                }
            }
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                NavigationView {
                    MediaDetailView(
                        mediaType: mediaType,
                        isOwner: true,
                        userFavorite: nil,
                        onDelete: {
                            // Handle delete based on media type
                            handleMediaDelete(mediaType: mediaType)
                        },
                        onUpdate: {
                            // Refresh the review feed
                            Task {
                                await viewModel.fetchFavorites()
                            }
                        }
                    )
                    .environmentObject(authViewModel)
                }
            }
        }
        .background(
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
            .hidden()
        )
    }
}



// MARK: - Helper Functions
private func extractArtworkUrlFromMetadata(_ metadata: String?) -> String {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return ""
    }
    
    // Try multiple possible keys for artwork URL
    let possibleKeys = ["artworkUrl", "albumArtUrl", "artwork_url", "album_art_url", "imageUrl", "image_url"]
    
    for key in possibleKeys {
        if let url = metadata[key] as? String, !url.isEmpty {
            return url
        }
    }
    
    return ""
}

private func extractAlbumArtUrlFromMetadata(_ metadata: String?, itemType: String) -> String? {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return nil
    }
    
    if itemType == "song" {
        return json["albumArtUrl"] as? String
    } else if itemType == "album" {
        return json["albumArtUrl"] as? String ?? json["artworkUrl"] as? String
    }
    return nil
}

// MARK: - Unified Reviews View
struct UnifiedReviewsView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var showReviewCreation: Bool
    
    @State private var showMediaDetail = false
    @State private var selectedMediaDetail: MediaDetailView.MediaType?
    @State private var selectedSongForDetail: Song? = nil
    @State private var pendingSongForDetail: Song? = nil
    @State private var searchText = ""
    @State private var searchResults: [ReviewCreationModal.SearchResult] = []
    @State private var selectedItem: ReviewCreationModal.SearchResult?
    @State private var showReviewModal = false
    @State private var reviewToDelete: UserFavorite? = nil
    @State private var showDeleteAlert = false
    
    private var combinedReviews: [UserFavorite] {
        return viewModel.userFavorites
    }
    
    var body: some View {
        VStack(spacing: showReviewCreation ? 20 : 0) {

            
            // Search bar (shown when adding review)
            if showReviewCreation {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        
                        TextField("Search for songs or albums...", text: $searchText)
                            .textFieldStyle(PlainTextFieldStyle())
                        
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                    .padding(.horizontal, 20)
                    
                    // Search results
                    if !searchText.isEmpty && !searchResults.isEmpty {
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(searchResults, id: \.id) { result in
                                    ProfileSearchResultRow(
                                        result: result,
                                        isSelected: selectedItem?.id == result.id
                                    ) {
                                        selectedItem = result
                                        searchText = result.title
                                        // Immediately show the modal after selection
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            showReviewModal = true
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .frame(maxHeight: 200)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            if combinedReviews.isEmpty {
                EmptyReviewsView()
            } else {
                // Grid Layout for Reviews (3 columns Instagram style)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0)
                ], spacing: 0) {
                    ForEach(combinedReviews) { review in
                        ReviewGridCard(review: review)
                            .onTapGesture {
                                handleReviewTap(review)
                            }
                            .onLongPressGesture {
                                reviewToDelete = review
                                showDeleteAlert = true
                            }
                    }
                }
            }
        }
        .onChange(of: searchText) { newValue in
            performSearch(query: newValue)
        }
        .alert("Delete Review", isPresented: $showDeleteAlert) {
            Button("Cancel", role: .cancel) {
                reviewToDelete = nil
            }
            Button("Delete", role: .destructive) {
                if let review = reviewToDelete {
                    Task {
                        await deleteReview(review)
                    }
                }
                reviewToDelete = nil
            }
        } message: {
            if let review = reviewToDelete {
                Text("Are you sure you want to delete your review of '\(review.title ?? "Unknown")'? This action cannot be undone.")
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let item = selectedItem {
                Group {
                    switch item {
                    case .song(let song):
                        UnifiedReviewView.create(
                            for: song,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.fetchUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .album(let album):
                        UnifiedReviewView.create(
                            for: album,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.fetchUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    case .artist(let artist):
                        UnifiedReviewView.create(
                            for: artist,
                            isPresented: $showReviewModal,
                            onSuccess: {
                                Task {
                                    await viewModel.fetchUserFavorites()
                                }
                                // Clear selection after successful submission
                                selectedItem = nil
                                searchText = ""
                                // Explicitly close the modal
                                showReviewModal = false
                            }
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $showMediaDetail) {
            if let mediaType = selectedMediaDetail {
                MediaDetailView(
                    mediaType: mediaType,
                    isOwner: true,
                    userFavorite: nil,
                    onDelete: {
                        // Handle delete based on media type
                        Task {
                            switch mediaType {
                            case .song(let song):
                                await viewModel.removeFavoriteSong(song)
                            case .album(let album):
                                await viewModel.removeFavoriteAlbum(album)
                            case .artist(let artist):
                                await viewModel.removeFavoriteArtist(artist)
                            }
                            showMediaDetail = false
                        }
                    }
                )
            }
        }
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
    }
    
    private func handleReviewTap(_ review: UserFavorite) {
        // Parse metadata to get artwork URL
        var albumArtUrl = ""
        if let metadataString = review.itemMetadata,
           let metadataData = metadataString.data(using: .utf8),
           let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] {
            albumArtUrl = metadata["artworkUrl"] as? String ?? metadata["albumArtUrl"] as? String ?? ""
        }
        
        // Create a Song object for navigation
        let song = Song(
            id: UUID(),
            title: review.title ?? "Unknown",
            artist: review.artist ?? "Unknown Artist",
            album: review.album ?? "Unknown Album",
            albumArtUrl: albumArtUrl,
            duration: 0,
            genre: nil,
            releaseDate: nil,
            createdAt: review.createdAt,
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
        selectedSongForDetail = song
    }
    
    private func performSearch(query: String) {
        guard !query.isEmpty else {
            searchResults = []
            return
        }
        
        Task {
            do {
                async let songsTask = viewModel.searchSongs(query: query)
                async let albumsTask = viewModel.searchAlbums(query: query)
                
                let (songs, albums) = try await (songsTask, albumsTask)
                
                await MainActor.run {
                    var results: [ReviewCreationModal.SearchResult] = []
                    
                    // Add songs (limit to 5)
                    results.append(contentsOf: songs.prefix(5).map { ReviewCreationModal.SearchResult.song($0) })
                    
                    // Add albums (limit to 5)
                    results.append(contentsOf: albums.prefix(5).map { ReviewCreationModal.SearchResult.album($0) })
                    
                    self.searchResults = results
                }
            } catch {
                print("Search error: \(error)")
                await MainActor.run {
                    self.searchResults = []
                }
            }
        }
    }
    
    private func deleteReview(_ review: UserFavorite) async {
        do {
            switch review.itemType {
            case "song":
                if let song = review.toSong() {
                    await viewModel.removeFavoriteSong(song)
                }
            case "album":
                if let album = review.toAlbum() {
                    await viewModel.removeFavoriteAlbum(album)
                }
            case "artist":
                if let artistName = review.title {
                    await viewModel.removeFavoriteArtist(artistName)
                }
            default:
                break
            }
            
            // Refresh the user favorites after deletion
            await viewModel.fetchUserFavorites()
        } catch {
            print("Error deleting review: \(error)")
        }
    }
}

struct ReviewGridCard: View {
    let review: UserFavorite
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            artworkSection
            contentSection
        }
    }
    
    private var artworkSection: some View {
        let artworkUrl = extractArtworkUrlFromMetadata(review.itemMetadata)
        
        return ZStack(alignment: .topTrailing) {
            // Main artwork with improved handling
            Group {
                if !artworkUrl.isEmpty {
                    AsyncImage(url: URL(string: artworkUrl)) { phase in
                        switch phase {
                        case .empty:
                            placeholderView
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        case .failure:
                            placeholderView
                        @unknown default:
                            placeholderView
                        }
                    }
                    .aspectRatio(1, contentMode: .fill)
                    .clipped()
                } else {
                    placeholderView
                }
            }
            
            // Star rating in top-right corner - pill-shaped badge
            if let rating = review.rating, rating > 0 {
                HStack(spacing: 3) {
                    Text("\(Int(round(rating)))")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "#FFD700"))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.5))
                        .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
                )
                .padding(.top, 8)
                .padding(.trailing, 8)
            }
        }
    }
    
    private var placeholderView: some View {
        Rectangle()
            .fill(Color(.systemGray5))
            .aspectRatio(1, contentMode: .fill)
            .overlay(
                Image(systemName: getPlaceholderIcon())
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
            )
    }
    
    private func getPlaceholderIcon() -> String {
        switch review.itemType {
        case "song":
            return "music.note"
        case "album":
            return "rectangle.stack"
        case "artist":
            return "person.circle"
        default:
            return "music.note"
        }
    }
    
    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            
            // Title and Artist at bottom - enhanced text visibility
            VStack(alignment: .leading, spacing: 2) {
                Text(review.title ?? "Unknown")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
                
                Text(review.artist ?? "Unknown Artist")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                    .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

struct EmptyReviewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.circle")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Reviews Yet")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Start reviewing your favorite music to see them here")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Review Card Component
struct ReviewCard: View {
    let review: UserFavorite
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                // Album Art
                let albumArtUrl = extractAlbumArtUrlFromMetadata(review.itemMetadata, itemType: review.itemType)
                AsyncImage(url: URL(string: albumArtUrl ?? "")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(hex: "#F2F2F7"))
                        .overlay(
                            Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                                .font(.system(size: 24))
                                .foregroundColor(Color(hex: "#8E8E93"))
                        )
                }
                .frame(width: .infinity, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Title and Artist
                VStack(alignment: .leading, spacing: 4) {
                    Text(review.title ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: "#007AFF"))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    Text(review.artist ?? "Unknown Artist")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    // Type indicator
                    HStack {
                        Image(systemName: review.itemType == "song" ? "music.note" : "square.stack")
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: "#007AFF"))
                        Text(review.itemType == "song" ? "Song" : "Album")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color(hex: "#007AFF"))
                        Spacer()
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Profile Search Result Row
struct ProfileSearchResultRow: View {
    let result: ReviewCreationModal.SearchResult
    let isSelected: Bool
    let onTap: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: {
            isPressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                onTap()
                isPressed = false
            }
        }) {
            HStack(spacing: 12) {
                // Artwork
                AsyncImage(url: URL(string: result.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: iconName)
                                .font(.system(size: 20))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 50, height: 50)
                .cornerRadius(8)
                
                // Content info
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(result.subtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                // Selection indicator
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 20))
                        .foregroundColor(.blue)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.green.opacity(0.1) : Color.clear)
            )
        }
        .scaleEffect(isPressed ? 0.95 : 1.0)
        .animation(.easeInOut(duration: 0.1), value: isPressed)
        .buttonStyle(PlainButtonStyle())
    }
    
    private var iconName: String {
        switch result {
        case .song: return "music.note"
        case .album: return "opticaldisc"
        case .artist: return "person.fill"
        }
    }
}

// MARK: - ProfileView Extension
private extension ProfileView {
    var isCurrentUser: Bool {
        return authViewModel.user?.id == viewModel.user?.id
    }
    
    func loadAllRatings() async {
        await loadSongRatings()
        await loadAlbumRatings()
        await loadArtistRatings()
    }
    
    func loadSongRatings() async {
        var ratings: [UUID: Double] = [:]
        
        for song in viewModel.favoriteSongs {
            if let rating = await UnifiedReviewService.shared.getRating(for: song) {
                ratings[song.id] = rating
            }
        }
        
        await MainActor.run {
            self.songRatings = ratings
        }
    }
    
    func loadAlbumRatings() async {
        var ratings: [String: Double] = [:]
        
        for album in viewModel.favoriteAlbums {
            if let rating = await UnifiedReviewService.shared.getRating(for: album) {
                ratings[album.id.uuidString] = rating
            }
        }
        
        await MainActor.run {
            self.albumRatings = ratings
        }
    }
    
    func loadArtistRatings() async {
        var ratings: [String: Double] = [:]
        
        for artist in viewModel.favoriteArtists {
            if let rating = await UnifiedReviewService.shared.getRating(for: artist) {
                ratings[artist] = rating
            }
        }
        
        await MainActor.run {
            self.artistRatings = ratings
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
    func addAlbumToFavorites(_ album: Album) {
        Task {
            await viewModel.addFavoriteAlbum(album)
        }
        viewModel.albumSearchText = ""
        viewModel.debouncedAlbumResults = []
    }
    
    func addArtistToFavorites(_ artist: String) {
        Task {
            await viewModel.addFavoriteArtist(artist)
        }
        viewModel.artistSearchText = ""
        viewModel.debouncedArtistResults = []
    }
    
    // MARK: - Review Feed Navigation
    func handleReviewTap(review: UserFavorite) {
        // Convert UserFavorite to MediaType and show MediaDetailView
        if let mediaType = convertUserFavoriteToMediaType(review) {
            selectedMediaDetail = mediaType
            showMediaDetail = true
        }
    }
    
    func handleMediaDelete(mediaType: MediaDetailView.MediaType) {
        Task {
            switch mediaType {
            case .song(let song):
                await viewModel.removeFavoriteSong(song)
            case .album(let album):
                await viewModel.removeFavoriteAlbum(album)
            case .artist(let artist):
                await viewModel.removeFavoriteArtist(artist)
            }
            showMediaDetail = false
        }
    }
    
    func convertUserFavoriteToMediaType(_ favorite: UserFavorite) -> MediaDetailView.MediaType? {
        switch favorite.itemType {
        case "song":
            if let song = favorite.toSong() {
                return .song(song)
            }
        case "album":
            if let album = favorite.toAlbum() {
                return .album(album)
            }
        case "artist":
            if let artistName = favorite.title {
                return .artist(artistName)
            }
        default:
            break
        }
        return nil
    }
}

#Preview {
    ProfileView(homeViewModel: HomeViewModel())
        .environmentObject(AuthViewModel())
        .environmentObject(MusicPlatformAuthViewModel())
} 

// MARK: - Followers Following View
struct FollowersFollowingView: View {
    @ObservedObject var viewModel: ProfileViewModel
    let type: FollowType
    let searchText: String
    
    enum FollowType {
        case followers
        case following
        
        var title: String {
            switch self {
            case .followers: return "Followers"
            case .following: return "Following"
            }
        }
    }
    
    private var data: [Profile] {
        let baseData: [Profile]
        switch type {
        case .followers: baseData = viewModel.followers
        case .following: baseData = viewModel.following
        }
        
        // Filter by search text if provided
        if searchText.isEmpty {
            return baseData
        } else {
            return baseData.filter { profile in
                let displayName = profile.display_name ?? ""
                let username = profile.username ?? ""
                let bio = profile.bio ?? ""
                
                return displayName.localizedCaseInsensitiveContains(searchText) ||
                       username.localizedCaseInsensitiveContains(searchText) ||
                       bio.localizedCaseInsensitiveContains(searchText)
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            // Items List
            if data.isEmpty {
                EmptyFollowersFollowingView(type: type, isSearching: !searchText.isEmpty)
                    .padding(.horizontal, 20)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(Array(data.prefix(5).enumerated()), id: \.element.id) { index, item in
                        TopFollowersRow(profile: item)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .onAppear {
            Task {
                await viewModel.fetchFollowerInfo()
            }
        }
    }
}



struct TopFollowersRow: View {
    let profile: Profile
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isLoadingRelationship = false
    
    var body: some View {
                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
            HStack(spacing: 12) {
                // Profile Avatar
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 50)
                    .cornerRadius(25)
                
                // Profile Info
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.display_name ?? profile.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if let bio = profile.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    } else if let username = profile.username {
                        Text(username)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                Spacer()
                
                // Follow/Unfollow Button
                relationshipButton
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            Task {
                await loadRelationshipStatus()
            }
        }
    }
    
    @ViewBuilder
    private var relationshipButton: some View {
        if isLoadingRelationship {
            ProgressView()
                .scaleEffect(0.8)
                .frame(width: 88, height: 32)
        } else {
            switch relationshipStatus {
            case .following:
                Button(action: { 
                    Task { await unfollowUser() }
                }) {
                    Text("Following")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                
            case .notFollowing:
                Button(action: { 
                    Task { await followUser() }
                }) {
                    Text("Follow")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 88, height: 32)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                
            case .pending:
                Button(action: {}) {
                    Text("Requested")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 88, height: 32)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                .disabled(true)
                
            case .isSelf:
                EmptyView()
            }
        }
    }
    
    private func loadRelationshipStatus() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        do {
            let status = try await RelationshipService.shared.getRelationshipStatus(for: userId)
            await MainActor.run {
                self.relationshipStatus = status
            }
        } catch {
            // Handle error silently
        }
    }
    
    private func followUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        isLoadingRelationship = true
        
        do {
            let isPrivate = profile.privacy_settings?.is_private_account ?? false
            try await RelationshipService.shared.follow(userId: userId, isPrivate: isPrivate)
            await MainActor.run {
                self.relationshipStatus = isPrivate ? .pending : .following
                self.isLoadingRelationship = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
    
    private func unfollowUser() async {
        guard let userId = UUID(uuidString: profile.id) else { return }
        
        isLoadingRelationship = true
        
        do {
            try await RelationshipService.shared.unfollow(userId: userId)
            await MainActor.run {
                self.relationshipStatus = .notFollowing
                self.isLoadingRelationship = false
            }
        } catch {
            await MainActor.run {
                self.isLoadingRelationship = false
            }
        }
    }
}

struct SearchResultsView: View {
    @ObservedObject var viewModel: ProfileViewModel
    let type: FollowersFollowingView.FollowType
    let searchText: String
    
    private var filteredData: [Profile] {
        let baseData: [Profile]
        switch type {
        case .followers: baseData = viewModel.followers
        case .following: baseData = viewModel.following
        }
        
        return baseData.filter { profile in
            let displayName = profile.display_name ?? ""
            let username = profile.username ?? ""
            let bio = profile.bio ?? ""
            
            return displayName.localizedCaseInsensitiveContains(searchText) ||
                   username.localizedCaseInsensitiveContains(searchText) ||
                   bio.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if filteredData.isEmpty {
                // No results found
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 24, weight: .light))
                        .foregroundColor(.secondary)
                    
                    Text("No results found")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .padding(.horizontal, 20)
            } else {
                // Search results list
                LazyVStack(spacing: 8) {
                    ForEach(filteredData, id: \.id) { profile in
                        TopFollowersRow(profile: profile)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
        )
        .padding(.horizontal, 20)
    }
}

struct RecentlyPlayedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSongForDetail: Song? = nil
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recently Listened")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            
                            Text("Your latest music activity")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color(.systemGray6))
                                    .frame(width: 36, height: 36)
                                
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.primary)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        emptyStateView
                    } else {
                        recentlyPlayedList
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .background(
            NavigationLink(
                destination: Group {
                    if let song = selectedSongForDetail {
                        NewSongDetailView(song: song)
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
            .hidden()
        )
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Image(systemName: "music.note.list")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No recent activity")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Start listening to music to see your recent activity here")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    private var recentlyPlayedList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(Array(viewModel.listeningHistory.prefix(50).enumerated()), id: \.element.id) { index, entry in
                    if let song = entry.song {
                        recentlyPlayedRow(song: song, timestamp: entry.timestamp, index: index)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.vertical, 20)
        }
        .refreshable {
            await viewModel.fetchListeningHistory()
        }
    }
    
    private func recentlyPlayedRow(song: Song, timestamp: Date, index: Int) -> some View {
        HStack(spacing: 16) {
            // Song artwork
            MusicArtworkView(song: song)
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                .onTapGesture {
                    selectedSongForDetail = song
                }
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text(formatTimestamp(timestamp))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    private func sourceDisplayName(_ source: String) -> String {
        switch source.lowercased() {
        case "apple_music": return "Apple Music"
        case "spotify": return "Spotify"
        default: return source.capitalized
        }
    }
}

struct EmptyFollowersFollowingView: View {
    let type: FollowersFollowingView.FollowType
    let isSearching: Bool
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: isSearching ? "magnifyingglass" : (type == .followers ? "person.2" : "person.2.fill"))
                .font(.system(size: 24, weight: .light))
                .foregroundColor(.secondary)
            
            Text(isSearching ? "No results found" : "No \(type.title.lowercased()) yet")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

// MARK: - Replies View
struct RepliesView: View {
    @ObservedObject var viewModel: ProfileViewModel
    let searchText: String
    @State private var replies: [Codable] = []
    @State private var isLoading = false
    @State private var hasMoreData = true
    @State private var currentPage = 0
    
    private let pageSize = 20
    
    private var filteredReplies: [Codable] {
        if searchText.isEmpty {
            return replies
        } else {
            return replies.filter { reply in
                let content: String
                let authorName: String
                
                if let reviewComment = reply as? ReviewComment {
                    content = reviewComment.content.lowercased()
                    authorName = (reviewComment.author?.display_name ?? reviewComment.author?.username ?? "").lowercased()
                } else if let discoveryComment = reply as? DiscoveryComment {
                    content = discoveryComment.content.lowercased()
                    authorName = (discoveryComment.author?.display_name ?? discoveryComment.author?.username ?? "").lowercased()
                } else {
                    return false
                }
                
                let searchLower = searchText.lowercased()
                return content.contains(searchLower) || authorName.contains(searchLower)
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            if isLoading && replies.isEmpty {
                ProgressView()
                    .padding(.top, 20)
            } else if filteredReplies.isEmpty {
                EmptyRepliesView()
                    .padding(.horizontal, 20)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(filteredReplies.enumerated()), id: \.offset) { index, reply in
                        VStack(spacing: 0) {
                            TwitterCommentRow(
                                parent: getParentType(for: reply),
                                comment: reply,
                                onReply: { /* Handle reply if needed */ },
                                onDelete: {
                                    Task {
                                        await loadReplies()
                                    }
                                },
                                navigateToParent: true
                            )
                            
                            if index < filteredReplies.count - 1 {
                                Divider()
                                    .padding(.horizontal, 16)
                            }
                        }
                    }
                    
                    if hasMoreData && !isLoading && searchText.isEmpty {
                        Button(action: loadMoreReplies) {
                            Text("Load More")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.blue)
                                .padding(.vertical, 8)
                        }
                    }
                    
                    if isLoading {
                        ProgressView()
                            .padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 0)
            }
        }
        .onAppear {
            if replies.isEmpty {
                loadReplies()
            }
        }
    }
    
    private func loadReplies() {
        guard !isLoading else { return }
        isLoading = true
        
        Task {
            do {
                guard let session = AuthService.shared.session else { return }
                let userId = session.user.id
                
                let newReplies = try await ReviewCommentService.shared.getAllUserComments(
                    userId: userId,
                    limit: pageSize,
                    offset: 0
                )
                
                await MainActor.run {
                    self.replies = newReplies
                    self.currentPage = 1
                    self.hasMoreData = newReplies.count == pageSize
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
                print("Error loading replies: \(error)")
            }
        }
    }
    
    private func loadMoreReplies() {
        guard !isLoading && hasMoreData else { return }
        isLoading = true
        
        Task {
            do {
                guard let session = AuthService.shared.session else { return }
                let userId = session.user.id
                
                let newReplies = try await ReviewCommentService.shared.getAllUserComments(
                    userId: userId,
                    limit: pageSize,
                    offset: currentPage * pageSize
                )
                
                await MainActor.run {
                    self.replies.append(contentsOf: newReplies)
                    self.currentPage += 1
                    self.hasMoreData = newReplies.count == pageSize
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
                print("Error loading more replies: \(error)")
            }
        }
    }
    
    private func getParentType(for comment: Codable) -> TwitterCommentRow.ParentType {
        if let reviewComment = comment as? ReviewComment {
            return .review(id: reviewComment.reviewId)
        } else if let discoveryComment = comment as? DiscoveryComment {
            return .discovery(id: discoveryComment.discoveryId)
        } else {
            // Fallback - should not happen
            return .review(id: "")
        }
    }
}

struct ReplyRowView: View {
    let reply: ReviewComment
    @State private var showReviewDetail = false
    @State private var review: UserFavorite?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                // Profile avatar
                ProfileAvatar(avatarUrl: reply.author?.avatar_url, size: 40)
                    .cornerRadius(20)
                
                VStack(alignment: .leading, spacing: 4) {
                    // User info and timestamp
                    HStack {
                        Text(reply.author?.display_name ?? reply.author?.username ?? "Unknown")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text(timeAgoString(from: reply.createdAt))
                            .font(.system(size: 12, weight: .regular))
                            .foregroundColor(.secondary)
                        
                        Spacer()
                    }
                    
                    // Reply content
                    Text(reply.content)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.primary)
                        .lineLimit(3)
                    
                    // Context info (what review this was on)
                    if let review = review {
                        Button(action: { showReviewDetail = true }) {
                            HStack(spacing: 4) {
                                Image(systemName: "message")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                Text("on \(review.title ?? "review")")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.blue)
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .onAppear {
            loadReviewContext()
        }
        .sheet(isPresented: $showReviewDetail) {
            if let review = review {
                ReviewDetailView(favorite: review, profile: reply.author)
            }
        }
    }
    
    private func loadReviewContext() {
        Task {
            do {
                let reviews: [UserFavorite] = try await SupabaseService.shared.client.database
                    .from("reviews")
                    .select("*")
                    .eq("id", value: reply.reviewId)
                    .execute()
                    .value
                
                await MainActor.run {
                    self.review = reviews.first
                }
            } catch {
                print("Error loading review context: \(error)")
            }
        }
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct EmptyRepliesView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "message")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(.secondary)
            
            Text("No comments yet")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
            
            Text("Your comments on reviews and discoveries will appear here")
                .font(.system(size: 12, weight: .regular))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
} 
