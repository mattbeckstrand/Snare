import SwiftUI

struct FriendsMusicView: View {
    @StateObject private var viewModel = FriendsMusicViewModel()

    var body: some View {
        VStack(alignment: .leading) {
            Text("Friends' Activity")
                .font(.title2)
                .bold()
                .padding(.leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(viewModel.friends) { friend in
                        Button(action: {
                            Task { await viewModel.selectFriend(friend) }
                        }) {
                            VStack {
                                AsyncImage(url: URL(string: friend.avatarUrl ?? "")) { image in
                                    image.resizable()
                                } placeholder: {
                                    Color.gray
                                }
                                .frame(width: 60, height: 60)
                                .clipShape(Circle())
                                Text(friend.displayName ?? friend.username)
                                    .font(.caption)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal)
            }

            if let friend = viewModel.selectedFriend {
                Text("\(friend.displayName ?? friend.username)'s Recent Plays")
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
        .task {
            await viewModel.loadFriends()
        }
    }
} 