import SwiftUI

struct FollowingMusicView: View {
    @StateObject private var viewModel = FollowingMusicViewModel()

    var body: some View {
        VStack(alignment: .leading) {
            headerView
            followingScrollView
            selectedUserContent
        }
        .task {
            await viewModel.loadFollowing()
        }
    }
    
    private var headerView: some View {
        Text("Following Activity")
            .font(.title2)
            .bold()
            .padding(.leading)
    }
    
    private var followingScrollView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(viewModel.following) { user in
                    userButton(user)
                }
            }
            .padding(.horizontal)
        }
    }
    
    private func userButton(_ user: Profile) -> some View {
        Button(action: {
            Task { await viewModel.selectUser(user) }
        }) {
            VStack {
                AsyncImage(url: URL(string: user.avatar_url ?? "")) { image in
                    image.resizable()
                } placeholder: {
                    Color.gray
                }
                .frame(width: 60, height: 60)
                .clipShape(Circle())
                Text(user.display_name ?? user.username ?? "Unknown")
                    .font(.caption)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    @ViewBuilder
    private var selectedUserContent: some View {
        if let user = viewModel.selectedUser {
            Text("\(user.display_name ?? user.username ?? "Unknown")'s Recent Plays")
                .font(.headline)
                .padding(.leading)
            if viewModel.isLoading {
                ProgressView()
            } else {
                List(viewModel.userHistory) { entry in
                    if let userProfile = entry.user, let song = entry.song {
                        let user = User(from: userProfile)
                        ActivityRow(user: user, song: song, timestamp: entry.timestamp)
                    }
                }
            }
        } else {
            Text("Select a user to see their recent music.")
                .foregroundColor(.secondary)
                .padding()
        }
    }
} 
