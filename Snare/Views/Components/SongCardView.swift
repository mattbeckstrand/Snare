import SwiftUI

public struct SongCardView: View {
    let song: Song
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showReviewModal = false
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
                ArtworkView(item: .song(song))
                    .frame(width: 150, height: 150)
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 6, x: 0, y: 3)
            }
            .buttonStyle(PlainButtonStyle())

            // Song info - tap to open review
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
                showReviewModal = true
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
        .fullScreenCover(isPresented: $showReviewModal) {
            UnifiedReviewView.create(
                for: song,
                isPresented: $showReviewModal,
                onSuccess: {
                    // Review was added successfully
                }
            )
        }
    }
}
