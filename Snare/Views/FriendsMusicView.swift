import SwiftUI

struct FriendsMusicView: View {
    @StateObject private var viewModel = FriendsMusicViewModel()

    var body: some View {
        VStack(alignment: .leading) {
            headerView
            friendsScrollView
            selectedFriendContent
        }
        .task {
            await viewModel.loadFriends()
        }
    }
    
    private var headerView: some View {
        Text("Friends' Activity")
            .font(.title2)
            .bold()
            .padding(.leading)
    }
    
    private var friendsScrollView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(viewModel.friends) { friend in
                    friendButton(friend)
                }
            }
            .padding(.horizontal)
        }
    }
    
    private func friendButton(_ friend: Profile) -> some View {
        Button(action: {
            Task { await viewModel.selectFriend(friend) }
        }) {
            VStack {
                AsyncImage(url: URL(string: friend.avatar_url ?? "")) { image in
                    image.resizable()
                } placeholder: {
                    Color.gray
                }
                .frame(width: 60, height: 60)
                .clipShape(Circle())
                Text(friend.display_name ?? friend.username ?? "Unknown")
                    .font(.caption)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    @ViewBuilder
    private var selectedFriendContent: some View {
        if let friend = viewModel.selectedFriend {
            Text("\(friend.display_name ?? friend.username ?? "Unknown")'s Recent Plays")
                .font(.headline)
                .padding(.leading)
            if viewModel.isLoading {
                ProgressView()
            } else {
                List(viewModel.friendHistory) { entry in
                    ListeningHistoryRow(entry: entry)
                }
            }
        } else {
            Text("Select a friend to see their recent music.")
                .foregroundColor(.secondary)
                .padding()
        }
    }
} 
