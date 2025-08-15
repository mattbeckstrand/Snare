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

    @State private var showDebugInfo = false
    @State private var debugInfoText = ""
    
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
                await loadDataWithoutSync()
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
    
    /// Load data without triggering sync (for normal app usage)
    private func loadDataWithoutSync() async {
        guard let currentUserID = authViewModel.user?.id else { 
            return 
        }
        
        let profileUUID = UUID(uuidString: profile.id) ?? UUID()
        
        // Load data from cache/database only
        await viewModel.loadData(for: profileUUID, currentUserID: currentUserID)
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
    
    /// Returns most-recent entries with each song shown at most once
    private func uniqueRecentHistory(limit: Int) -> [ListeningHistory] {
        var seenSongIds: Set<UUID> = []
        var unique: [ListeningHistory] = []
        // Ensure newest first, then pick the first occurrence of each song
        for entry in viewModel.listeningHistory.sorted(by: { $0.timestamp > $1.timestamp }) {
            guard let song = entry.song else { continue }
            if !seenSongIds.contains(song.id) {
                unique.append(entry)
                seenSongIds.insert(song.id)
                if unique.count >= limit { break }
            }
        }
        return unique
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
            
            // Controls removed per request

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
                                Task<Void, Never> {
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
                        ForEach(uniqueRecentHistory(limit: 30)) { entry in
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
    }
} 