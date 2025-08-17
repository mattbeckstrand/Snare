import SwiftUI

public struct SongCardView: View {
    let song: Song
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    @State private var showDiscoverySheet = false
    @State private var selectedSongForDetail: Song? = nil
    
    public init(song: Song) {
        self.song = song
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Album artwork - tap to go to detail
            Button(action: {
                selectedSongForDetail = song
            }) {
                MusicArtworkView(song: song)
                    .frame(width: 150, height: 150)
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)
            }
            .buttonStyle(PlainButtonStyle())

            // Song info - tap to show action dialog
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .appTextStyle(.secondary)
                    .appForeground(AppColors.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .appTextStyle(.caption)
                    .appForeground(AppColors.secondary)
                    .lineLimit(1)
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
        )
        .sheet(isPresented: $showDiscoverySheet) {
            ShareDiscoverySheet(song: song) {
                showDiscoverySheet = false
            }
        }
        .sheet(isPresented: $showReviewModal) {
            UnifiedReviewView.create(
                for: song,
                isPresented: $showReviewModal,
                onSuccess: {
                    // Review was added successfully
                }
            )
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
}
