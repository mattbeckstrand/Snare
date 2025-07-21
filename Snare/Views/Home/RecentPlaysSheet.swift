import SwiftUI

struct RecentPlaysSheet: View {
    let profile: Profile
    @ObservedObject var followingMusicVM: FollowingMusicViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    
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
                // NavigationLink for song detail navigation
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
            }
            .background(Color(.systemBackground))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .navigationBarItems(
                trailing: Button("Done") {
                    followingMusicVM.selectedUser = nil
                }
            )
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
                            await followingMusicVM.selectUser(profile)
                        }
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Add to Discovery") {
                showDiscoverySheet = true
            }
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
                ProfileAvatar.large(avatarUrl: profile.avatar_url)
            }
            .buttonStyle(PlainButtonStyle())
            
            VStack(spacing: 4) {
                Text(profile.display_name ?? profile.username ?? "User")
                    .appTextStyle(.headline)
                Text("Recently Played")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
            }
            
            // Add View Profile button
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
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(followingMusicVM.userHistory) { entry in
                    if let song = entry.song {
                        SongRow(
                            song: song, 
                            timestamp: entry.timestamp, 
                            source: nil,
                            onAlbumArtTapped: {
                                selectedSongForDetail = song
                            }
                        )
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