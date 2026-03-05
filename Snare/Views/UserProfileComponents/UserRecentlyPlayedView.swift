import SwiftUI

// MARK: - Helper Functions
private func extractArtworkUrlFromMetadata(_ metadata: String?) -> String {
    guard let metadataString = metadata,
          let metadataData = metadataString.data(using: .utf8),
          let metadata = try? JSONSerialization.jsonObject(with: metadataData) as? [String: Any] else {
        return ""
    }
    
    let possibleKeys = ["artworkUrl", "albumArtUrl", "artwork_url", "album_art_url", "imageUrl", "image_url"]
    
    for key in possibleKeys {
        if let url = metadata[key] as? String, !url.isEmpty {
            return url
        }
    }
    
    return ""
}



struct UserRecentlyPlayedView: View {
    @ObservedObject var viewModel: UserProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemBackground).ignoresSafeArea(edges: .top)
                
                VStack(spacing: 0) {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recently Listened")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Text("Latest music activity")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Content
                    if viewModel.listeningHistory.isEmpty {
                        VStack(spacing: 24) {
                            Image(systemName: "music.note.list")
                                .appTextStyle(.display)
                                .foregroundColor(.secondary)
                            
                            VStack(spacing: 8) {
                                Text("No recent activity")
                                    .appTextStyle(.headline)
                                    .foregroundColor(.primary)
                                
                                Text("This user's listening activity will appear here")
                                    .appTextStyle(.body)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(uniqueRecentHistory(from: viewModel.listeningHistory, limit: 30)) { entry in
                                    if let song = entry.song {
                                        UserRecentlyPlayedRow(
                                            song: song, 
                                            timestamp: entry.timestamp, 
                                            index: 0,
                                            onArtworkTap: {
                                                selectedSongForDetail = song
                                            },
                                            onCardTap: {
                                                selectedSong = song
                                                showActionDialog = true
                                            }
                                        )
                                        .padding(.horizontal, 20)
                                    }
                                }
                            }
                            .padding(.vertical, 20)
                        }
                        .refreshable {
                            // Refresh listening history
                            Task {
                                let userIdString = viewModel.user?.id ?? ""
                                let userUUID = UUID(uuidString: userIdString) ?? UUID()
                                await viewModel.fetchListeningHistory(for: userUUID)
                            }
                        }
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationStack {
                NewSongDetailView(song: song)
                    .environmentObject(authViewModel)
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSong {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Review was added successfully
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") { showReviewModal = true }
            Button("Cancel", role: .cancel) { }
        }
    }
    
    // Dedupe recent plays by song, newest-first, limit to match RecentPlaysSheet
    private func uniqueRecentHistory(from history: [ListeningHistory], limit: Int) -> [ListeningHistory] {
        var seenSongIds: Set<UUID> = []
        var unique: [ListeningHistory] = []
        for entry in history.sorted(by: { $0.timestamp > $1.timestamp }) {
            guard let song = entry.song else { continue }
            if !seenSongIds.contains(song.id) {
                unique.append(entry)
                seenSongIds.insert(song.id)
                if unique.count >= limit { break }
            }
        }
        return unique
    }
}

struct UserRecentlyPlayedRow: View {
    let song: Song
    let timestamp: Date
    let index: Int
    let onArtworkTap: () -> Void
    let onCardTap: () -> Void
    
    var body: some View {
        HStack(spacing: 16) {
            // Song artwork
            ArtworkView(item: .song(song))
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text(formatTimestamp(timestamp))
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: Color.primary.opacity(0.1), radius: 8, x: 0, y: 2)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onArtworkTap()
        }
        .onLongPressGesture {
            onCardTap()
        }
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct UserProfileView_Previews: PreviewProvider {
    static var previews: some View {
        UserProfileView(userID: UUID())
            .environmentObject(AuthViewModel())
    }
}
