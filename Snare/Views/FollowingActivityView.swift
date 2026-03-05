import SwiftUI

struct FollowingActivityView: View {
    @StateObject private var viewModel = FollowingActivityViewModel()
    
    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading {
                    ProgressView("Loading activity...")
                } else if viewModel.listeningHistory.isEmpty {
                    emptyStateView
                } else {
                    activityList
                }
            }
            .navigationTitle("Following Activity")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        viewModel.refreshActivity()
                    }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .onAppear {
                viewModel.refreshActivity()
            }
        }
    }
    
    private var activityList: some View {
        List(viewModel.listeningHistory) { entry in
            if let userProfile = entry.user, let song = entry.song {
                let user = User(from: userProfile)
                NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: user.id) ?? UUID())) {
                    ActivityRow(user: user, song: song, timestamp: entry.timestamp)
                }
            }
        }
        .listStyle(PlainListStyle())
    }
    
    private var emptyStateView: some View {
        VStack {
            Image(systemName: "music.mic.circle")
                .font(.system(size: 60))
                .foregroundColor(.secondary)
            Text("No Activity Yet")
                .font(.title2)
                .bold()
                .padding(.top)
            Text("Follow people to see what they're listening to here.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }
}

// Preview
struct FollowingActivityView_Previews: PreviewProvider {
    static var previews: some View {
        FollowingActivityView()
    }
} 
