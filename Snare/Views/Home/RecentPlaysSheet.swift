import SwiftUI

struct RecentPlaysSheet: View {
    @StateObject private var viewModel: UserProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var cacheManager = HomeViewCacheManager.shared
    private let profile: Profile
    
    init(profile: Profile) {
        self.profile = profile
        self._viewModel = StateObject(wrappedValue: UserProfileViewModel())
    }
    
    // Local UI state
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewCover = false
    @State private var showDiscoverySheet = false
    @State private var showReviewModal = false
    @State private var showUserProfile = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var isRefreshing = false
    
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
                guard let currentUserID = authViewModel.user?.id else { return }
                await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
                
                // Also refresh the centralized cache to ensure consistency
                await refreshCentralizedCache()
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
    }
    
    // MARK: - Data Management
    
    private func performRefresh() async {
        // Prevent multiple simultaneous refreshes
        guard !isRefreshing else { return }
        
        isRefreshing = true
        
        // Add timeout protection to prevent hanging
        let refreshTask = Task {
            do {
                // Try the complex refresh first
                await withTaskGroup(of: Void.self) { group in
                    // Refresh the centralized cache (simplified)
                    group.addTask {
                        await refreshCentralizedCache()
                    }
                    
                    // Refresh the view model data (simplified)
                    group.addTask {
                        await refreshData()
                    }
                }
            } catch {
                print("[RecentPlaysSheet] Error in performRefresh: \(error.localizedDescription)")
                // Fallback: just refresh the view model data
                await refreshData()
            }
        }
        
        // Add timeout protection
        let timeoutTask = Task {
            try? await Task.sleep(nanoseconds: 10_000_000_000) // 10 seconds timeout
            refreshTask.cancel()
        }
        
        // Wait for refresh to complete or timeout
        do {
            await refreshTask.value
        } catch {
            print("[RecentPlaysSheet] Refresh task was cancelled or failed: \(error.localizedDescription)")
            // Final fallback: use simple refresh
            await simpleRefresh()
        }
        timeoutTask.cancel()
        
        isRefreshing = false
    }
    
    private func refreshCentralizedCache() async {
        do {
            // Use the simplified refresh method to prevent crashes
            await cacheManager.refreshRecentPlaysSimple()
        } catch {
            print("[RecentPlaysSheet] Error refreshing centralized cache: \(error.localizedDescription)")
            // Fallback: just refresh the view model data
            await refreshData()
        }
    }
    
    private func refreshData() async {
        do {
            guard let currentUserID = authViewModel.user?.id else { return }
            
            // Use the simplified refresh method to prevent crashes
            if let userID = viewModel.currentUserID {
                await viewModel.refreshDataSimple()
            } else {
                // Fallback to regular load
                await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
            }
        } catch {
            print("[RecentPlaysSheet] Error refreshing data: \(error.localizedDescription)")
            // Final fallback: just reload the data without any complex operations
            guard let currentUserID = authViewModel.user?.id else { return }
            await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
        }
    }
    
    private func forceQuickSync() async {
        do {
            // Use a simple sync approach to prevent crashes
            await MusicServiceManager.shared.quickSync()
            
            // Refresh the centralized cache (simplified)
            await refreshCentralizedCache()
        } catch {
            print("[RecentPlaysSheet] Error in forceQuickSync: \(error.localizedDescription)")
            // Fallback: just refresh the data without sync
            await refreshData()
        }
    }
    
    /// SIMPLE: Refresh data without any sync operations to prevent crashes
    private func simpleRefresh() async {
        print("[RecentPlaysSheet] Simple refresh begin")
        
        do {
            // Just refresh the view model data without any complex operations
            guard let currentUserID = authViewModel.user?.id else { return }
            await viewModel.loadData(for: UUID(uuidString: profile.id)!, currentUserID: currentUserID)
            
            print("[RecentPlaysSheet] Simple refresh completed")
        } catch {
            print("[RecentPlaysSheet] Error in simpleRefresh: \(error.localizedDescription)")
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
                        Text(isRefreshing ? "Refreshing..." : "Loading recent plays...")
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
                        
                        // Add a refresh button for empty state
                        Button("Refresh") {
                            Task {
                                await performRefresh()
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 40)
                } else {
                    ForEach(viewModel.listeningHistory) { entry in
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
                    
                    // Add a refresh indicator at the bottom
                    if isRefreshing {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Syncing latest plays...")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 20)
                    }
                }
            }
            .padding(.vertical, 24)
        }
    }
} 