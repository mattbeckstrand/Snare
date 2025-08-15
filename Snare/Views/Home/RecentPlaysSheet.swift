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

    @State private var showDebugInfo = false
    @State private var debugInfoText = ""

    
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
            Task {
                // Always load fresh data immediately for responsiveness
                await loadCachedDataInstantly()
                
                // Check if we need to refresh for even fresher data
                await ensureFreshData()
            }
        }
        .refreshable {
            await performRefresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .recentPlaysUpdated)) { _ in
            // Refresh data when recent plays are updated elsewhere in the app
            Task {
                await refreshData()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .reviewCreated)) { _ in
            // Update cache when new reviews are created
            Task {
                await updateCacheWithNewActivity()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .discoveryCreated)) { _ in
            // Update cache when new discoveries are created
            Task {
                await updateCacheWithNewActivity()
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
                        Task {
                            await refreshData()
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
        .sheet(isPresented: $showDebugInfo) {
            NavigationView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Sync Debug Information")
                        .font(.headline)
                        .padding(.bottom, 8)
                    
                    ScrollView {
                        Text(debugInfoText)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.primary)
                            .multilineTextAlignment(.leading)
                    }
                    
                    Spacer()
                }
                .padding()
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarItems(trailing: Button("Done") {
                    showDebugInfo = false
                })
            }
        }
    }
    
    // MARK: - Data Management
    
    /// Load fresh data immediately for the most recent tracks
    private func loadCachedDataInstantly() async {
        // Always load fresh data immediately - no caching, just responsiveness
        print("[RecentPlaysSheet] Loading fresh data immediately")
        
        // Force a quick sync to get the latest listening history
        await MusicServiceManager.shared.quickSync()
        
        // Wait a moment for sync to complete and data to be stored
        try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
        
        // Load fresh data right away to ensure we have the latest 25 songs
        guard let currentUserID = authViewModel.user?.id else { return }
        await viewModel.loadData(for: UUID(uuidString: profile.id) ?? UUID(), currentUserID: currentUserID)
        
        // Force a UI refresh to show the new data
        await MainActor.run {
            // Trigger a UI update by toggling a state variable
            self.isRefreshing.toggle()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.isRefreshing.toggle()
            }
        }
        
        print("[RecentPlaysSheet] Fresh data loaded successfully")
    }
    
    // MARK: - Data Management
    
    private func performRefresh() async {
        // Prevent multiple simultaneous refreshes
        guard !isRefreshing else { return }
        
        isRefreshing = true
        
        print("[RecentPlaysSheet] Pull-to-refresh triggered - loading fresh data")
        
        // Force a quick sync to get the latest listening history
        await MusicServiceManager.shared.quickSync()
        
        // Wait a moment for sync to complete and data to be stored
        try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
        
        // Load fresh data immediately
        await refreshData()
        
        // Force a UI refresh to show the new data
        await MainActor.run {
            // Trigger a UI update by toggling a state variable
            self.isRefreshing.toggle()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.isRefreshing.toggle()
            }
        }
        
        isRefreshing = false
        
        print("[RecentPlaysSheet] Pull-to-refresh completed - fresh data loaded")
    }
    
    private func refreshCentralizedCache() async {
        // Always refresh with fresh data
        await refreshData()
    }
    
    private func refreshData() async {
        print("[RecentPlaysSheet] Refreshing data - getting latest listening history")
        
        do {
            guard let currentUserID = authViewModel.user?.id else { return }
            
            // Always load fresh data to ensure we have the latest 25 songs
            await viewModel.loadData(for: UUID(uuidString: profile.id) ?? UUID(), currentUserID: currentUserID)
            
            // Force a UI refresh to show the new data
            await MainActor.run {
                // Trigger a UI update by toggling a state variable
                self.isRefreshing.toggle()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.isRefreshing.toggle()
                }
            }
            
            print("[RecentPlaysSheet] Data refreshed successfully")
            
        } catch {
            print("[RecentPlaysSheet] Error refreshing data: \(error.localizedDescription)")
            // Final fallback: just reload the data without any complex operations
            guard let currentUserID = authViewModel.user?.id else { return }
            await viewModel.loadData(for: UUID(uuidString: profile.id) ?? UUID(), currentUserID: currentUserID)
        }
    }
    
    private func forceQuickSync() async {
        // Force a quick sync and refresh data
        print("[RecentPlaysSheet] Force quick sync triggered")
        await MusicServiceManager.shared.quickSync()
        await refreshData()
    }
    
    /// SIMPLE: Refresh data without any sync operations to prevent crashes
    private func simpleRefresh() async {
        print("[RecentPlaysSheet] Simple refresh begin")
        
        do {
            // Just refresh the view model data without any complex operations
            guard let currentUserID = authViewModel.user?.id else { return }
            await viewModel.loadData(for: UUID(uuidString: profile.id) ?? UUID(), currentUserID: currentUserID)
            
            print("[RecentPlaysSheet] Simple refresh completed")
        } catch {
            print("[RecentPlaysSheet] Error in simpleRefresh: \(error.localizedDescription)")
        }
    }
    
    /// Check if we have fresh data and refresh if needed
    private func ensureFreshData() async {
        print("[RecentPlaysSheet] Checking data freshness")
        
        // Check if we have recent data (within last 5 minutes)
        let hasRecentData = viewModel.listeningHistory.contains { entry in
            let timeSincePlayed = Date().timeIntervalSince(entry.timestamp)
            return timeSincePlayed < 300 // 5 minutes
        }
        
        if !hasRecentData {
            print("[RecentPlaysSheet] No recent data found, forcing refresh")
            await forceRefreshViewModel()
        } else {
            print("[RecentPlaysSheet] Data is fresh, no refresh needed")
        }
    }
    
    /// Force refresh the view model data and ensure UI updates
    private func forceRefreshViewModel() async {
        print("[RecentPlaysSheet] Force refreshing view model data")
        
        // Force reload data
        guard let currentUserID = authViewModel.user?.id else { return }
        await viewModel.loadData(for: UUID(uuidString: profile.id) ?? UUID(), currentUserID: currentUserID)
        
        // Force UI refresh
        await MainActor.run {
            self.isRefreshing.toggle()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.isRefreshing.toggle()
            }
        }
        
        print("[RecentPlaysSheet] View model force refreshed")
    }
    
    /// Update cache with new activity (for real-time updates)
    private func updateCacheWithNewActivity() async {
        // Force refresh to get the latest data
        await forceRefreshViewModel()
    }
    
    /// Immediate cache update for new listening activity
    private func immediateCacheUpdate() async {
        print("[RecentPlaysSheet] Performing immediate data refresh")
        
        // Force a quick sync to get the latest data
        await MusicServiceManager.shared.quickSync()
        
        // Wait for sync to complete
        try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
        
        // Force refresh the view model with latest data
        await forceRefreshViewModel()
        
        print("[RecentPlaysSheet] Immediate data refresh completed")
    }
    
    /// Show most recent tracks from current session
    private func showMostRecentTracks() async {
        print("[RecentPlaysSheet] Showing most recent tracks from current session")
        
        // Force a quick sync to get the latest data
        await MusicServiceManager.shared.quickSync()
        
        // Wait a moment for sync to complete
        try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
        
        // Force refresh the view model with latest data
        await forceRefreshViewModel()
        
        print("[RecentPlaysSheet] Most recent tracks displayed")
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
            
            // Sync status and controls
            VStack(spacing: 8) {
                // Sync status text
                Text(viewModel.syncStatus)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(viewModel.isSyncing ? .blue : .secondary)
                
                // Error display if any
                if let error = viewModel.error {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                
                // Warning if listening history is disabled
                if !viewModel.isListeningHistoryEnabled() {
                    Text("⚠️ Listening history is disabled in settings")
                        .font(.system(size: 12))
                        .foregroundColor(.orange)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                
                // Force resync button
                Button(action: {
                    Task {
                        await viewModel.forceRefreshListeningHistory()
                    }
                }) {
                    HStack(spacing: 6) {
                        if viewModel.isSyncing {
                            ProgressView()
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .medium))
                        }
                        Text(viewModel.isSyncing ? "Syncing..." : "Force Resync")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(viewModel.isSyncing ? Color.gray : Color(hex: "#007AFF"))
                    )
                }
                .disabled(viewModel.isSyncing)
                .buttonStyle(PlainButtonStyle())
                
                // Manual sync button (syncs platforms without clearing data)
                Button(action: {
                    Task {
                        await viewModel.manualPlatformSync()
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 14, weight: .medium))
                        Text("Sync Platforms")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(hex: "#34C759"))
                    )
                }
                .disabled(viewModel.isSyncing)
                .buttonStyle(PlainButtonStyle())
                
                // Debug info button
                Button(action: {
                    Task {
                        debugInfoText = await viewModel.getSyncDebugInfo()
                        showDebugInfo = true
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 12))
                        Text("Debug Info")
                            .font(.system(size: 12))
                    }
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.1))
                    )
                }
                .buttonStyle(PlainButtonStyle())
                
                // Last sync info
                if let lastSync = viewModel.lastSyncDate {
                    Text("Last synced: \(lastSync, style: .relative) ago")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            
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
                      
                        // Add manual sync button when no data
                        if !viewModel.isSyncing {
                            Button(action: {
                                Task {
                                    await viewModel.forceRefreshListeningHistory()
                                }
                            }) {
                                Text("Sync Music Platforms")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(Color(hex: "#007AFF"))
                                    )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }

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