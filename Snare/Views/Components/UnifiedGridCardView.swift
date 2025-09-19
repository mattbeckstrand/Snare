import SwiftUI

struct UnifiedGridCardView: View {
    let result: DiscoverViewModel.UnifiedSearchResult
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showActionDialog = false
    @State private var showReviewModal = false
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
            
            // Content info - tap to open review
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
            .onTapGesture { showReviewModal = true }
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
        .fullScreenCover(isPresented: $showReviewModal) {
            handleReviewModal()
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review") {
                showReviewModal = true
            }
            Button("Cancel", role: .cancel) { }
        }
    }
    
    @ViewBuilder
    private var artworkView: some View {
        switch result {
        case .song(let song):
            ArtworkView(item: .song(song))
        case .album(let album):
            ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl))
        case .artist(let artistName):
            ArtworkView(item: .artist(name: artistName, url: nil))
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
    
    // Discovery sheet removed
    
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
    
    // Recommendation label removed
} 