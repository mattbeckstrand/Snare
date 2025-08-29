import SwiftUI
import Combine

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
    @State private var initialDbLoadComplete = false
    @State private var initialSyncAttemptComplete = false
    @State private var skeletonMinDisplayEnd = Date()
    @State private var backgroundRefreshDebounceTask: Task<Void, Never>? = nil
    @State private var cancellables: Set<AnyCancellable> = []

    // Navigation to DM thread after sending
    @State private var navigateToConversationId: String? = nil
    @State private var isNavigatingToThread: Bool = false
    @State private var showDMComposer: Bool = false
    @State private var pendingDMRecipient: Profile? = nil
    @State private var pendingDMSong: Song? = nil
    @State private var showSentToast: Bool = false

    @State private var showDebugInfo = false
    @State private var debugInfoText = ""
    @State private var backgroundSyncTimer: Timer?
    
    // Cache for unique history to avoid recalculating
    @State private var uniqueHistoryCache: [String: [ListeningHistory]] = [:]

    
    // MARK: - Initializer
    init(profile: Profile) {
        self.profile = profile
        self._viewModel = StateObject(wrappedValue: UserProfileViewModel())
    }

    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                header
                songList
            }
            .background(Color(.systemBackground))
            .navigationBarHidden(true)
        }
        // Hidden navigation link to open the conversation thread after send
        .background(
            Group {
                if let convoId = navigateToConversationId {
                    NavigationLink(
                        destination: ConversationThreadView(viewModel: ConversationThreadViewModel(conversationId: convoId)),
                        isActive: $isNavigatingToThread
                    ) { EmptyView() }
                    .hidden()
                }
            }
        )
        .sheet(isPresented: $showDMComposer) {
            if let recipient = pendingDMRecipient, let song = pendingDMSong {
                DMComposerSheet(recipient: recipient, song: song) { _ in
                    // Stay on this sheet's parent and show a brief confirmation toast
                    showSentToast = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        showSentToast = false
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if showSentToast {
                HStack(spacing: 8) {
                    Image(systemName: "paperplane.fill")
                        .foregroundColor(.white)
                    Text("Sent")
                        .foregroundColor(.white)
                        .font(.system(size: 14, weight: .semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.75))
                )
                .padding(.bottom, 24)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .task {
            await MainActor.run { skeletonMinDisplayEnd = Date().addingTimeInterval(0.4) }
            print("🟦 RecentPlays: task started for \(profile.id)")
            // Stage 1: Load cached data immediately (fast)
            await loadDataWithoutSync()
            
            // Stage 2: Start background sync (slow, but doesn't block UI)
            Task.detached(priority: .background) {
                await self.performBackgroundSync()
            }
            
            // Stage 3: Start auto-sync timer
            startBackgroundAutoSync()
        }
        .onDisappear {
            // Stop background sync when sheet closes
            stopBackgroundAutoSync()
            backgroundRefreshDebounceTask?.cancel()
        }
        .refreshable {
            await performLightningSync()
        }
        .onReceive(NotificationCenter.default.publisher(for: .listeningHistorySynced)) { _ in
            // Only refresh if this sheet is for the current user AND we're not already loading
            guard let currentUserId = authViewModel.user?.id,
                  profile.id == currentUserId,
                  !viewModel.isLoading else {
                return
            }
            
            // Clear cache when data changes
            uniqueHistoryCache.removeAll()
            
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
            Button("Share Recommendation") { showDiscoverySheet = true }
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
        
        print("🟦 RecentPlays: loadDataWithoutSync - profile: \(profile.id), currentUser: \(currentUserID)")
        
        // Check if we have recent cached data (less than 5 minutes old)
        // Use a simple check: if we already have data and it's not empty, use it
        if !viewModel.listeningHistory.isEmpty {
            // Use cached data - no need to reload
            print("🟦 RecentPlays: Using cached data with \(viewModel.listeningHistory.count) songs")
            await MainActor.run { initialDbLoadComplete = true }
            return
        }
        
        print("🟦 RecentPlays: No cached data, loading from database...")
        
        // Only load from database if cache is stale or empty
        await viewModel.loadData(for: profileUUID, currentUserID: currentUserID)
        
        print("🟦 RecentPlays: Database load complete, got \(viewModel.listeningHistory.count) songs")
        
        // Clear cache when new data is loaded
        uniqueHistoryCache.removeAll()
        
        await MainActor.run { initialDbLoadComplete = true }
    }
    
    /// Lightning fast force sync - only when explicitly requested
    private func performLightningSync() async {
        // Only run this when user explicitly requests it (pull-to-refresh)
        // Don't run automatically on sheet open
        guard let currentUserID = authViewModel.user?.id else { return }
        
        let profileUUID = UUID(uuidString: profile.id) ?? UUID()
        
        print("⚡ LightningSync: Starting for user \(profileUUID)")
        print("⚡ LightningSync: Current history count: \(viewModel.listeningHistory.count)")
        
        // Show loading indicator immediately
        await MainActor.run {
            self.isRefreshing = true
        }
        
        do {
            // Force a fresh sync every time
            print("⚡ LightningSync: Starting fresh sync")
            await MusicServiceManager.shared.quickSync()
            
            print("⚡ LightningSync: Sync completed, loading fresh data")
            
            // Load the fresh data immediately
            let beforeCount = viewModel.listeningHistory.count
            print("⚡ LightningSync: Before loadData - \(beforeCount) songs")
            
            // Force a complete refresh of the data
            await viewModel.loadData(for: profileUUID, currentUserID: currentUserID)
            
            // If loadData didn't work, try forcing a refresh
            if viewModel.listeningHistory.count == beforeCount {
                print("⚡ LightningSync: loadData didn't update, forcing refresh...")
                
                // Try to force refresh the listening history
                if let currentUserId = authViewModel.user?.id {
                    await viewModel.forceRefreshListeningHistory()
                }
            }
            
            let afterCount = viewModel.listeningHistory.count
            print("⚡ LightningSync: After loadData - \(afterCount) songs")
            print("⚡ LightningSync: Fresh data loaded")
            
            // Debug: Show what songs we actually have
            if afterCount > 0 {
                let recentSongs = viewModel.listeningHistory.prefix(5).compactMap { 
                    "\($0.song?.title ?? "Unknown") - \($0.timestamp.formatted(date: .omitted, time: .shortened))"
                }
                print("⚡ LightningSync: Recent songs: \(recentSongs)")
            }
            
        } catch {
            print("❌ LightningSync: Sync failed: \(error.localizedDescription)")
            print("❌ LightningSync: Error details: \(error)")
            
            // Fallback: try to load cached data if sync fails
            await viewModel.loadData(for: profileUUID, currentUserID: currentUserID)
        }
        
        // Hide loading indicator
        await MainActor.run {
            self.isRefreshing = false
        }
        
        print("⚡ LightningSync: Completed")
    }
    
    /// Start background auto-sync every 2 minutes instead of 30 seconds
    private func startBackgroundAutoSync() {
        print("🔄 BackgroundSync: Starting auto-sync timer")
        
        // Stop any existing timer
        stopBackgroundAutoSync()
        
        // Create new timer that syncs every 2 minutes instead of 30 seconds
        backgroundSyncTimer = Timer.scheduledTimer(withTimeInterval: 120.0, repeats: true) { _ in
            Task {
                await self.performBackgroundSync()
            }
        }
    }
    
    /// Stop background auto-sync
    private func stopBackgroundAutoSync() {
        if let timer = backgroundSyncTimer {
            print("🔄 BackgroundSync: Stopping auto-sync timer")
            timer.invalidate()
            backgroundSyncTimer = nil
        }
    }
    
    /// Background sync without UI updates
    private func performBackgroundSync() async {
        guard let currentUserID = authViewModel.user?.id else { return }
        let profileUUID = UUID(uuidString: profile.id) ?? UUID()
        
        print("🔄 BackgroundSync: Auto-sync triggered")
        let beforeCount = viewModel.listeningHistory.count
        print("🔄 BackgroundSync: Before sync - \(beforeCount) songs")

        // Debounced inline refresh indicator (avoid flicker)
        await MainActor.run {
            backgroundRefreshDebounceTask?.cancel()
            backgroundRefreshDebounceTask = Task {
                try? await Task.sleep(nanoseconds: 600_000_000) // 600ms
                await MainActor.run { self.isRefreshing = true }
            }
        }

        do {
            // Quick sync in background
            await MusicServiceManager.shared.quickSync()

            // Reload history directly to avoid toggling isLoading
            await viewModel.fetchListeningHistory(for: profileUUID)

            let afterCount = viewModel.listeningHistory.count
            print("🔄 BackgroundSync: After sync - \(afterCount) songs")
            if afterCount > beforeCount {
                let newSongs = viewModel.listeningHistory.prefix(3).compactMap {
                    "\($0.song?.title ?? "Unknown") - \($0.timestamp.formatted(date: .omitted, time: .shortened))"
                }
                print("🔄 BackgroundSync: New songs detected: \(newSongs)")
            } else {
                print("🔄 BackgroundSync: No new songs detected")
            }
            print("🔄 BackgroundSync: Auto-sync completed")
        } catch {
            print("❌ BackgroundSync: Auto-sync failed: \(error.localizedDescription)")
        }
        await MainActor.run {
            backgroundRefreshDebounceTask?.cancel()
            isRefreshing = false
            initialSyncAttemptComplete = true
        }
    }
    

    
    /// Returns most-recent entries with each song shown at most once
    private func uniqueRecentHistory(limit: Int) -> [ListeningHistory] {
        // Cache the result to avoid recalculating multiple times
        let cacheKey = "\(viewModel.listeningHistory.count)_\(limit)"
        if let cached = uniqueHistoryCache[cacheKey] {
            return cached
        }
        
        var seenSongIds: Set<UUID> = []
        var unique: [ListeningHistory] = []
        

        
        // Ensure newest first, then pick the first occurrence of each song
        var totalProcessed = 0
        for entry in viewModel.listeningHistory.sorted(by: { $0.timestamp > $1.timestamp }) {
            totalProcessed += 1
            guard let song = entry.song else { continue }
            if !seenSongIds.contains(song.id) {
                unique.append(entry)
                seenSongIds.insert(song.id)
                if unique.count >= limit {
                    break 
                }
            } else {
            
            }
        }
        
        
        if unique.count > 0 {
            let songTitles = unique.prefix(3).compactMap { 
                "\($0.song?.title ?? "Unknown") - \($0.timestamp.formatted(date: .omitted, time: .shortened))"
            }
    
        }
        
        // Cache the result
        uniqueHistoryCache[cacheKey] = unique
        
        return unique
    }
    

    
    // MARK: - Sub-views
    private var header: some View {
        HStack(spacing: 16) {
            // Avatar on the left
            Button(action: {
                showUserProfile = true
            }) {
                ProfileAvatar(avatarUrl: profile.avatar_url, size: 96, showNewMusicIndicator: true, userId: profile.id)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Content on the right, with improved hierarchy and styling
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.display_name ?? profile.username ?? "User")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text("Recently Played")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 4) {
                // Subtle, modern "View Profile" button
                Button(action: { showUserProfile = true }) {
                    Text("View Profile")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.systemGray5))
                        .clipShape(Capsule())
                }
                .buttonStyle(PlainButtonStyle())

                // Last updated time below the button, single line
                if let last = viewModel.listeningHistory.map({ $0.timestamp }).max() {
                    Text("Updated \(last.smartTimeAgoDisplay())")
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                // Skeletons during initial load/sync to avoid empty-first flicker
                let shouldShowSkeletons = viewModel.listeningHistory.isEmpty && (!initialDbLoadComplete || !initialSyncAttemptComplete || Date() < skeletonMinDisplayEnd)
                if shouldShowSkeletons {
                    LazyVStack(spacing: 6) {
                        ForEach(0..<8, id: \.self) { _ in
                            SkeletonSongRow()
                                .padding(.horizontal, 12)
                        }
                    }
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
                                    await performLightningSync()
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
                            
                            // Add helpful text about common sync issues
                            Text("Note: Some Apple Music warnings are normal and won't affect your data")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.top, 8)
                                .padding(.horizontal, 20)
                        }

                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 40)
                } else {
                    // Show the actual song data with optimized rendering
                    // Cache the unique songs to avoid recalculating multiple times
                    let uniqueSongs = uniqueRecentHistory(limit: 30)
                    
                    LazyVStack(spacing: 6) {
                        ForEach(uniqueSongs) { entry in
                            if let song = entry.song {
                                ZStack(alignment: .topTrailing) {
                                    SongRow(
                                        song: song,
                                        timestamp: nil,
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
                                    // Message-about-this button (only when viewing someone else's story)
                                    if let currentUserId = authViewModel.user?.id, currentUserId != profile.id {
                                        Button(action: { presentDMComposer(for: song) }) {
                                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(.white)
                                                .padding(8)
                                                .background(Circle().fill(Color.accentColor))
                                                .shadow(radius: 2)
                                        }
                                        .padding(10)
                                        .accessibilityLabel("Message about this song")
                                    }
                                }
                                .padding(.horizontal, 12)
                            }
                        }
                    }
                    
                    // Show refresh indicator at bottom if syncing
                    if isRefreshing {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Loading fresh data...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 20)
                    }
                }
            }
            .padding(.vertical, 10)
        }
    }
}

// MARK: - DM helpers
extension RecentPlaysSheet {
    private func presentDMComposer(for song: Song) {
        guard let myUserId = authViewModel.user?.id else { return }
        guard myUserId != profile.id else { return }
        pendingDMRecipient = profile
        pendingDMSong = song
        showDMComposer = true
    }
}

// MARK: - Skeleton Components

private struct SkeletonSongRow: View {
    @Environment(\.colorScheme) private var colorScheme
    
    // Match SongRow card styling
    private var cardBackground: Color {
        colorScheme == .dark ? Color(.secondarySystemBackground) : Color(.systemBackground)
    }
    
    private var shadowColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.08)
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color.primary.opacity(0.1) : Color.primary.opacity(0.05)
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // Album artwork skeleton
            SkeletonView()
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            
            // Song info skeleton
            VStack(alignment: .leading, spacing: 6) {
                SkeletonView().frame(height: 16).cornerRadius(4)
                SkeletonView().frame(width: 140, height: 14).cornerRadius(4)
            }
            
            Spacer()
            
            // Timestamp skeleton
            VStack(alignment: .trailing, spacing: 4) {
                SkeletonView().frame(width: 60, height: 12).cornerRadius(4)
            }
        }
        .padding(12)
        .background(cardBackground)
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(borderColor, lineWidth: 0.5)
        )
        .shadow(color: shadowColor, radius: 4, x: 0, y: 2)
    }
} 
