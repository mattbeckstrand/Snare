import SwiftUI

struct FriendsActivityView: View {
    @StateObject private var viewModel = FriendsActivityViewModel()
    @State private var showingMusicPlatformConnect = false
    @State private var newConnectionAdded = false
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var musicPlatformAuthViewModel: MusicPlatformAuthViewModel
    
    var body: some View {
        NavigationView {
            Group {
                if viewModel.isLoading {
                    ProgressView("Loading activity...")
                } else if viewModel.listeningHistory.isEmpty {
                    emptyStateView
                } else {
                    activityList
                }
            }
            .navigationTitle("Friends Activity")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        showingMusicPlatformConnect = true
                    }) {
                        Image(systemName: "music.note.list")
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        viewModel.refreshActivity()
                    }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .sheet(isPresented: $showingMusicPlatformConnect, onDismiss: {
                if newConnectionAdded {
                    viewModel.refreshActivity()
                    newConnectionAdded = false // Reset
                }
            }) {
                MusicPlatformConnectView(context: .profile) {
                    newConnectionAdded = true
                }
                .environmentObject(authViewModel)
                .environmentObject(musicPlatformAuthViewModel)
            }
            .alert("Error", isPresented: .constant(viewModel.error != nil)) {
                Button("OK") {
                    viewModel.error = nil
                }
            } message: {
                if let error = viewModel.error {
                    Text(error)
                }
            }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "music.note")
                .font(.system(size: 50))
                .foregroundColor(.gray)
            
            Text("No Activity Yet")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("Connect your music accounts to see what your friends are listening to.")
                .multilineTextAlignment(.center)
                .foregroundColor(.gray)
                .padding(.horizontal)
            
            Button(action: {
                showingMusicPlatformConnect = true
            }) {
                Text("Connect Music Accounts")
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.blue)
                    .cornerRadius(8)
            }
        }
        .padding()
    }
    
    private var activityList: some View {
        List {
            ForEach(viewModel.listeningHistory) { entry in
                ListeningHistoryRow(entry: entry)
            }
        }
        .refreshable {
            await viewModel.refreshActivityAsync()
        }
    }
}

struct ListeningHistoryRow: View {
    let entry: ListeningHistory
    
    var body: some View {
        HStack(spacing: 12) {
            // Album Art
            AsyncImage(url: URL(string: entry.song?.albumArtUrl ?? "")) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray.opacity(0.2)
            }
            .frame(width: 50, height: 50)
            .cornerRadius(4)
            
            // Song Info
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.song?.title ?? "Unknown Title")
                    .font(.headline)
                    .lineLimit(1)
                
                Text(entry.song?.artist ?? "Unknown Artist")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .lineLimit(1)
                
                Text(timeAgo(from: entry.timestamp))
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            // Platform Icon
            if let platform = entry.platform {
                Image(platform.apiIdentifier == "spotify" ? "spotify_icon" : "apple_music_icon")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 20, height: 20)
            } else {
                Image("music_note")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 20, height: 20)
            }
        }
        .padding(.vertical, 8)
    }
    
    private func timeAgo(from date: Date) -> String {
        let calendar = Calendar.current
        let now = Date()
        let components = calendar.dateComponents([.minute, .hour, .day], from: date, to: now)
        
        if let day = components.day, day > 0 {
            return day == 1 ? "Yesterday" : "\(day) days ago"
        } else if let hour = components.hour, hour > 0 {
            return "\(hour)h ago"
        } else if let minute = components.minute, minute > 0 {
            return "\(minute)m ago"
        } else {
            return "Just now"
        }
    }
} 
