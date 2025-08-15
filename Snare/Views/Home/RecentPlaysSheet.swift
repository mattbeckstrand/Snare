import SwiftUI

struct RecentPlaysSheet: View {
    @StateObject private var viewModel: UserProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    private let profile: Profile
    
    // Local UI state
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewCover = false
    @State private var showDiscoverySheet = false
    @State private var showReviewModal = false
    @State private var showUserProfile = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var isRefreshing = false
    
    // MARK: - Initializer
    init(profile: Profile) {
        self.profile = profile
        self._viewModel = StateObject(wrappedValue: UserProfileViewModel())
    }

    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                header
                Divider()
                songList
            }
            .background(Color(.systemBackground))
            .navigationBarHidden(true)
        }
        .onAppear {
            Task<Void, Never> {
                await loadDataWithoutSync()
                // If this sheet is for the current user, perform a force resync
                if let currentUserId = authViewModel.user?.id, profile.id == currentUserId {
                    await viewModel.forceRefreshListeningHistory()
                }
            }
        }
        .refreshable {
            await loadData()
        }
        .onReceive(NotificationCenter.default.publisher(for: .listeningHistorySynced)) { _ in
            // Only refresh if this sheet is for the current user
            guard let currentUserId = authViewModel.user?.id,
                  profile.id == currentUserId else {
                return
            }
            
            Task<Void, Never> {
                await fastServerRefreshWithoutSync()
            }
        }
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationView {
                NewSongDetailView(song: song)
                    .environmentObject(authViewModel)
            }
        }
        .fullScreenCover(isPresented: $showReviewCover) {
            if let song = selectedSong {
                SimpleReviewFeed.songReviews(
                    title: "Song Reviews",
                    onReviewTapped: { review, profile in
                        // Handle review tap
                    }
                )
            }
        }
        .sheet(isPresented: $showDiscoverySheet) {
            if let song = selectedSong {
                ShareDiscoverySheet(song: song) {
                    showDiscoverySheet = false
                }
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSong {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Refresh data after review is added
                        Task<Void, Never> {
                            await loadDataWithoutSync()
                        }
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Recommend Song") { showDiscoverySheet = true }
            Button("Cancel", role: .cancel) { }
        }
        .fullScreenCover(isPresented: $showUserProfile) {
            if let uuid = UUID(uuidString: profile.id) {
                ProfileNavigationHelper.profileView(for: uuid)
                    .environmentObject(authViewModel)
            }
        }
    }
    
    // MARK: - Data Management
    
    /// Load data without triggering sync (for normal app usage)
    private func loadDataWithoutSync() async {
        guard let currentUserID = authViewModel.user?.id else { 
            return 
        }
        
        let profileUUID = UUID(uuidString: profile.id) ?? UUID()
        
        // Load data from cache/database only
        await viewModel.loadData(for: profileUUID, currentUserID: currentUserID)
    }
    
    /// Quickly fetch fresh data from server without triggering platform sync
    private func fastServerRefreshWithoutSync() async {
        guard let currentUserID = authViewModel.user?.id else { 
            return 
        }
        let profileUUID = UUID(uuidString: profile.id) ?? UUID()
        // Clear cache so the next load pulls fresh results from Supabase
        SupabaseService.shared.clearListeningHistoryCache(for: profileUUID)
        await viewModel.loadData(for: profileUUID, currentUserID: currentUserID)
    }
    
    /// Run a lightweight Apple Music sync, then reload from server
    private func quickAppleMusicUpdate() async {
        // Only attempt if the user is authenticated
        guard AuthService.shared.session != nil else { return }
        // Perform a small Apple-only sync to pick up the very latest plays
        _ = await ListeningHistoryService.shared.syncAppleMusicHistory(limit: 10)
        // Reload from server cache to reflect new items
        await fastServerRefreshWithoutSync()
    }
    
    /// Load data with sync (for manual refresh)
    private func loadData() async {
        guard let currentUserID = authViewModel.user?.id else { 
            return 
        }
        
        let profileUUID = UUID(uuidString: profile.id) ?? UUID()
        
        // Clear cache for fresh data
        SupabaseService.shared.clearListeningHistoryCache(for: profileUUID)
        
        // Always sync when manually refreshing
        await performSync()
        
        // Reload data after sync
        await viewModel.loadData(for: profileUUID, currentUserID: currentUserID)
    }
    
    private func performSync() async {
        await MainActor.run {
            self.isRefreshing = true
        }
        
        // Trigger sync
        await MusicServiceManager.shared.quickSync()
        
        await MainActor.run {
            self.isRefreshing = false
        }
    }
    

    
    // MARK: - Sub-views
    private var header: some View {
        VStack(spacing: 12) {
            Button(action: {
                showUserProfile = true
            }) {
                ProfileAvatar.large(avatarUrl: profile.avatar_url, userId: profile.id, showNewMusicIndicator: true)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Name first
            Text(profile.display_name ?? profile.username ?? "User")
                .appTextStyle(.headline)
            
            // View Profile button second
            Button(action: {
                showUserProfile = true
            }) {
                Text("View Profile")
                    .appTextStyle(.secondary)
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 20)
                            .fill(Color(hex: "#007AFF"))
                    )
            }
            .buttonStyle(PlainButtonStyle())
            
            // Recently Played text third
            Text("Recently Played")
                .appTextStyle(.secondary)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if viewModel.isLoading || isRefreshing {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text(isRefreshing ? "Loading fresh data..." : "Loading recent plays...")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 40)
                } else if viewModel.listeningHistory.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "music.note")
                            .appTextStyle(.display)
                            .foregroundColor(.gray.opacity(0.4))
                        Text("No recent plays")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 40)
                } else {
                    // Show fresh data directly with timestamp indicator
                    VStack(spacing: 12) {
                        // Show when data was last updated
                        HStack {
                            Image(systemName: "clock.arrow.circlepath")
                                .foregroundColor(.blue)
                            Text("Last updated: \(Date().formatted(date: .omitted, time: .shortened))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        
                        // Show the actual song data
                        ForEach(Array(viewModel.listeningHistory.prefix(30))) { entry in
                            if let song = entry.song {
                                SongRow(
                                    song: song, 
                                    timestamp: entry.timestamp, 
                                    source: nil,
                                    onAlbumArtTapped: {
                                        selectedSongForDetail = song
                                    },
                                    onRowTapped: {
                                        selectedSongForDetail = song
                                    },
                                    onLongPress: {
                                        selectedSong = song
                                        showActionDialog = true
                                    }
                                )
                                .padding(.horizontal, 20)
                            }
                        }
                    }
                    
                    // Add a refresh indicator at the bottom
                    if isRefreshing {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Loading fresh data...")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 20)
                    }
                }
            }
            .padding(.vertical, 24)
        }
        .refreshable {
            // Pull-to-refresh functionality
            await viewModel.forceRefreshListeningHistory()
        }
    }
} 