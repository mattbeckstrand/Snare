import SwiftUI

struct PopularSongCard: View {
    let popularSong: PopularSong
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    @State private var selectedSongForDetail: Song? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Album art with friend avatars overlay - tap to go to detail
            ZStack(alignment: .bottomTrailing) {
                ArtworkView(item: .song(popularSong.song))
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onTapGesture {
                        selectedSongForDetail = popularSong.song
                    }
                
                // Friend avatars overlay
                FriendAvatarsView(users: popularSong.friendsWhoListened.map(User.init))
                    .padding(.bottom, 4)
                    .padding(.trailing, 4)
            }
            
            // Song info below image - tap to open review
            VStack(alignment: .leading, spacing: 2) {
                Text(popularSong.song.title)
                    .appTextStyle(.footnote)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(popularSong.song.artist)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                // Simple listener count
                if popularSong.uniqueListeners > 0 {
                    Text("\(popularSong.uniqueListeners) listeners")
                        .font(.system(size: 9))
                        .foregroundColor(.gray)
                }
            }
            .onTapGesture { showReviewModal = true }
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
                for: popularSong.song,
                isPresented: $showReviewModal,
                onSuccess: {
                    // Review was added successfully
                }
            )
        }
        // No recommendation option
    }
} 
