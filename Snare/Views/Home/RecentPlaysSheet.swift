import SwiftUI

struct RecentPlaysSheet: View {
    @StateObject private var viewModel: UserProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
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
            }
            // Mark this profile as viewed so its new-music ring disappears
            NewMusicIndicatorService.shared.markProfileAsViewed(for: profile.id)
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
                            await viewModel.fetchListeningHistory()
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
                if viewModel.isLoading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("Loading recent plays...")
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
                }
            }
            .padding(.vertical, 24)
        }
    }
} 