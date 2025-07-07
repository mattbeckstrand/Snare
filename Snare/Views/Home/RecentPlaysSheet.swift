import SwiftUI

struct RecentPlaysSheet: View {
    let profile: Profile
    @ObservedObject var followingMusicVM: FollowingMusicViewModel
    
    // Local UI state
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewCover = false
    @State private var showDiscoverySheet = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                header
                Divider()
                songList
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
        // Present the review feed used elsewhere in the app
        .fullScreenCover(isPresented: $showReviewCover) {
            if let song = selectedSong {
                NavigationView {
                    SimpleReviewFeed.songReviews(
                        title: "Song Reviews",
                        onReviewTapped: { review, profile in
                            // Handle review tap
                        }
                    )
                }
            }
        }
        // Discovery share sheet
        .sheet(isPresented: $showDiscoverySheet) {
            if let song = selectedSong {
                ShareDiscoverySheet(song: song) {
                    showDiscoverySheet = false
                }
            }
        }
        // Choose action
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                guard let song = selectedSong else { return }
                // Ensure it's in favorites first so the review pager shows it
                Task {
                    await ProfileViewModel.shared.addFavoriteSong(song)
                    await MainActor.run {
                        showReviewCover = true
                    }
                }
            }
            Button("Add to Discovery") {
                showDiscoverySheet = true
            }
            Button("Cancel", role: .cancel) { }
        }
    }
    
    // MARK: - Sub-views
    private var header: some View {
        VStack(spacing: 12) {
            ProfileAvatar.large(avatarUrl: profile.avatar_url)
            Text(profile.display_name ?? profile.username ?? "User")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
            Text("Recently Played")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(followingMusicVM.userHistory) { entry in
                    if let song = entry.song {
                        SongRow(song: song, timestamp: entry.timestamp, source: nil)
                            .padding(.horizontal, 20)
                            .onTapGesture {
                                selectedSong = song
                                showActionDialog = true
                            }
                    }
                }
            }
            .padding(.vertical, 24)
        }
    }
} 