import SwiftUI

struct TopSongsFullListView: View {
    let songs: [PopularSongDaily]
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.presentationMode) private var presentationMode
    
    // Local UI state
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewCover = false
    @State private var showDiscoverySheet = false
    @State private var showReviewModal = false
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
                        // Note: This would need to be handled by the parent view model
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Share Recommendation") {
                showDiscoverySheet = true
            }
            Button("Cancel", role: .cancel) { }
        }
    }
    
    // MARK: - Sub-views
    private var header: some View {
        VStack(spacing: 12) {
            // Top Songs icon
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundColor(.blue)
            
            VStack(spacing: 4) {
                Text("Top Songs This Week")
                    .appTextStyle(.headline)
                Text("Most popular songs among your friends")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
    
    private var songList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(Array(songs.enumerated()), id: \.element.song.id) { index, entry in
                    TopSongRowWithActions(
                        song: entry.song,
                        listenCount: entry.metricCount,
                        rank: index + 1,
                        onAlbumArtTapped: {
                            selectedSongForDetail = entry.song
                        },
                        onRowTapped: {
                            selectedSongForDetail = entry.song
                        },
                        onLongPress: {
                            selectedSong = entry.song
                            showActionDialog = true
                        }
                    )
                    .padding(.horizontal, 20)
                }
            }
            .padding(.vertical, 24)
        }
    }
    
    // MARK: - Custom Song Row with Rank and Listen Count
    private struct TopSongRowWithActions: View {
        let song: Song
        let listenCount: Int
        let rank: Int
        let onAlbumArtTapped: (() -> Void)?
        let onRowTapped: (() -> Void)?
        let onLongPress: (() -> Void)?
        
        private var systemBackground: Color {
            #if canImport(UIKit)
            return Color(UIColor.systemBackground)
            #else
            return Color(.windowBackgroundColor)
            #endif
        }
        
        var body: some View {
            HStack(spacing: 16) {
                // Rank indicator
                Text("\(rank)")
                    .appTextStyle(.secondary)
                    .foregroundColor(.primary)
                    .frame(width: 22, alignment: .leading)
                
                // Album Artwork (with intelligent fallback)
                MusicArtworkView(song: song)
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                    .onTapGesture {
                        onAlbumArtTapped?()
                    }
                
                // Song Info
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title)
                        .appTextStyle(.body)
                        .appForeground(AppColors.primary)
                    
                    Text(song.artist)
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.secondary)
                }
                
                Spacer()
                
                // Listen count
                HStack(spacing: 3) {
                    Image(systemName: "headphones")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                    Text("\(listenCount)")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                }
            }
            .padding(12)
            .background(systemBackground)
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 2)
            .contentShape(Rectangle())
            .onTapGesture {
                onRowTapped?()
            }
            .onLongPressGesture {
                onLongPress?()
            }
        }
    }
}

struct TopSongsFullListView_Previews: PreviewProvider {
    static var previews: some View {
        TopSongsFullListView(songs: [])
            .environmentObject(AuthViewModel())
    }
} 