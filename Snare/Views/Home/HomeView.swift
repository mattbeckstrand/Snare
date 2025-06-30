import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @State private var showMyActivitySheet = false
    @State private var includeMyActivity = true
    @State private var showingAuthAlert = false
    @State private var showProfileEdit = false
    @State private var scrollOffset: CGFloat = 0
    
    private var filteredFollowingActivity: [FeedItem] {
        if includeMyActivity {
            return viewModel.followingActivity
        }
        guard let currentUserID = viewModel.currentUserID else {
            return viewModel.followingActivity // Don't filter if no user is logged in
        }
        return viewModel.followingActivity.filter { feedItem in
            switch feedItem {
            case .listening(let activity):
                return activity.userId != currentUserID
            case .review(let review, _):
                return UUID(uuidString: review.userId) != currentUserID
            }
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Header with greeting
                        headerSection
                            .offset(y: -scrollOffset * 0.3)
                        
                        // Syncing indicator
                        if viewModel.isSyncing {
                            syncingIndicator
                        }
                        
                        // Main content
                        content
                            .padding(.top, 20)
                    }
                }
                .coordinateSpace(name: "scroll")
                .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                    scrollOffset = value
                }
                .refreshable {
                    await viewModel.refresh()
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                Task {
                    await viewModel.refresh()
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
    
    private var headerSection: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greetingMessage)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Discover what's playing")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Button(action: {
                    showProfileEdit = true
                }) {
                    Image(systemName: "person.circle")
                        .font(.system(size: 28))
                        .foregroundColor(.black)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
        }
        .background(Color.white)
    }
    
    private var syncingIndicator: some View {
        HStack(spacing: 12) {
            LoadingView()
                .scaleEffect(0.7)
            
            Text("Syncing your music...")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                )
        )
        .padding(.horizontal, 20)
    }
    
    private var content: some View {
        VStack(spacing: 30) {
            // Recently Played Section
            VStack {
                HStack {
                    Text("Recently Played")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    Spacer()
                    NavigationLink(destination: MyActivityView()) {
                        Text("See All")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundColor(.accentColor)
                    }
                }
                .padding(.horizontal, 20)
                
                if viewModel.isLoading && viewModel.recentlyPlayed.isEmpty {
                    LoadingView()
                } else if let error = viewModel.error, viewModel.recentlyPlayed.isEmpty {
                    VStack {
                        Text(error)
                        if viewModel.appleMusicAuthStatus != .authorized {
                            Button("Authorize Apple Music") {
                                Task {
                                    await viewModel.requestAppleMusicAuth()
                                }
                            }
                        }
                    }
                } else if viewModel.recentlyPlayed.isEmpty {
                    emptyRecentlyPlayedView
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(viewModel.recentlyPlayed) { song in
                                NavigationLink(destination: SongDetailView(song: song, isOwner: true, onDelete: {})) {
                                    SongCardView(song: song)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    }
                }
            }
            
            // Following Activity Section
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Following Activity")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Spacer()
                    Button(action: { showMyActivitySheet = true }) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 20))
                    }
                }
                .padding(.horizontal, 20)
                
                if viewModel.isLoading && viewModel.followingActivity.isEmpty {
                    LoadingView()
                } else if let error = viewModel.error, viewModel.followingActivity.isEmpty {
                    Text(error)
                } else if viewModel.followingActivity.isEmpty {
                    Text("No activity yet. Follow some people to see what they're listening to!")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .padding(.horizontal, 20)
                } else {
                    let activities = filteredFollowingActivity
                    LazyVStack(spacing: 16) {
                        ForEach(activities) { activity in
                            followingActivityRow(for: activity)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .sheet(isPresented: $showMyActivitySheet) {
            MyActivitySheet(includeMyActivity: $includeMyActivity)
        }
    }
    
    @ViewBuilder
    private func followingActivityRow(for activity: FeedItem) -> some View {
        switch activity {
        case .listening(let listeningActivity):
            if let userProfile = listeningActivity.user, let song = listeningActivity.song {
                let user = User(from: userProfile)
                NavigationLink(destination: UserProfileView(userID: UUID(uuidString: user.id) ?? UUID())) {
                    ActivityRow(user: user, song: song, timestamp: listeningActivity.timestamp)
                }
            }
        case .review(let review, let profile):
            let user = User(from: profile)
            NavigationLink(destination: UserProfileView(userID: UUID(uuidString: user.id) ?? UUID())) {
                ReviewActivityRow(user: user, review: review, timestamp: review.createdAt) 
            }
        }
    }
    
    private var emptyRecentlyPlayedView: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40))
                .foregroundColor(.gray.opacity(0.6))
            
            Text("No recently played music")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.black)
            
            Text("Play some music on Apple Music or Spotify to see it here.")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.gray.opacity(0.05))
        )
        .padding(.horizontal, 20)
    }
    
    private var greetingMessage: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 6..<12:
            return "Good Morning!"
        case 12..<18:
            return "Good Afternoon!"
        default:
            return "Good Evening!"
        }
    }
}

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
    }
} 
