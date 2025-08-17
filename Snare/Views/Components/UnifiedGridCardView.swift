import SwiftUI

struct UnifiedGridCardView: View {
    let result: DiscoverViewModel.UnifiedSearchResult
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    @State private var showDiscoverySheet = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: String? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Artwork - tap to go to detail
            Button(action: {
                handleArtworkTap()
            }) {
                artworkView
                    .frame(width: 150, height: 150)
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Content info - tap to show action dialog
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .appTextStyle(.secondary)
                    .appForeground(AppColors.primary)
                    .lineLimit(1)
                
                HStack(spacing: 4) {
                    Text(result.subtitle)
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                        .lineLimit(1)
                    
                    Text("•")
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                    
                    Text(result.type)
                        .appTextStyle(.caption)
                        .appForeground(AppColors.secondary)
                }
            }
            .onTapGesture {
                showActionDialog = true
            }
        }
        .background(
            NavigationLink(
                destination: Group {
                    if let song = selectedSongForDetail {
                        NewSongDetailView(song: song)
                    } else if let album = selectedAlbumForDetail {
                        AlbumDetailView(album: album)
                    } else if let artist = selectedArtistForDetail {
                        ArtistDetailView(artistName: artist)
                    } else {
                        EmptyView()
                    }
                },
                isActive: Binding(
                    get: { selectedSongForDetail != nil || selectedAlbumForDetail != nil || selectedArtistForDetail != nil },
                    set: { if !$0 { 
                        selectedSongForDetail = nil
                        selectedAlbumForDetail = nil
                        selectedArtistForDetail = nil
                    } }
                )
            ) {
                EmptyView()
            }
            .hidden()
        )
        .sheet(isPresented: $showDiscoverySheet) {
            handleDiscoverySheet()
        }
        .sheet(isPresented: $showReviewModal) {
            handleReviewModal()
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review") {
                showReviewModal = true
            }
            Button(recommendLabel) {
                showDiscoverySheet = true
            }
            Button("Cancel", role: .cancel) { }
        }
    }
    
    @ViewBuilder
    private var artworkView: some View {
        switch result {
        case .song(let song):
            MusicArtworkView(song: song)
        case .album(let album):
            AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
        case .artist(let artistName):
            ArtistArtworkView(artistName: artistName)
        }
    }
    
    private func handleArtworkTap() {
        switch result {
        case .song(let song):
            selectedSongForDetail = song
        case .album(let album):
            selectedAlbumForDetail = album
        case .artist(let artistName):
            selectedArtistForDetail = artistName
        }
    }
    
    @ViewBuilder
    private func handleDiscoverySheet() -> some View {
        switch result {
        case .song(let song):
            ShareDiscoverySheet(song: song) {
                showDiscoverySheet = false
            }
        case .album(let album):
            ShareDiscoverySheet(album: album) {
                showDiscoverySheet = false
            }
        case .artist(let artistName):
            ShareDiscoverySheet(artist: artistName) {
                showDiscoverySheet = false
            }
        }
    }
    
    @ViewBuilder
    private func handleReviewModal() -> some View {
        switch result {
        case .song(let song):
            UnifiedReviewView.create(
                for: song,
                isPresented: $showReviewModal,
                onSuccess: {
                    // Review was added successfully
                }
            )
        case .album(let album):
            UnifiedReviewView.create(
                for: album,
                isPresented: $showReviewModal,
                onSuccess: {
                    // Review was added successfully
                }
            )
        case .artist(let artistName):
            UnifiedReviewView.create(
                for: artistName,
                isPresented: $showReviewModal,
                onSuccess: {
                    // Review was added successfully
                }
            )
        }
    }
    
    private var recommendLabel: String {
        switch result {
        case .song: return "Share Recommendation"
        case .album: return "Share Recommendation"
        case .artist: return "Share Recommendation"
        }
    }
} 