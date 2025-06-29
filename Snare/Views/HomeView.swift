import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class HomeViewModel: ObservableObject, @unchecked Sendable {
    @Published var friendsActivity: [ListeningHistory] = []
    @Published var recentlyPlayed: [Song] = []
    @Published var isLoading = false
    @Published var isRefreshing = false
    @Published var error: String?
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var isSyncing = false
    @Published var currentUserID: UUID?
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        Task {
            await checkAppleMusicAuthStatus()
            await loadCurrentUser()
            await refreshAll()
        }
    }
    
    func loadCurrentUser() async {
        do {
            let userId = try await ProfileService.shared.getCurrentUserId()
            await MainActor.run {
                self.currentUserID = userId
            }
        } catch {
            await MainActor.run {
                self.currentUserID = nil
            }
        }
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await appleMusicService.authService.getCurrentAuthStatus()
    }
    
    func fetchRecentlyPlayed() async {
        guard let currentUserID = currentUserID else { return }
        isRefreshing = true
        error = nil
        
        do {
            let history = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 20)
            
            var uniqueSongs: [Song] = []
            var seenSongIDs = Set<UUID>()
            
            for entry in history {
                if let song = entry.song, !seenSongIDs.contains(song.id) {
                    uniqueSongs.append(song)
                    seenSongIDs.insert(song.id)
                }
            }
            
            await MainActor.run {
                self.recentlyPlayed = uniqueSongs
                self.isRefreshing = false
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch recently played music. \(error.localizedDescription)"
                self.isRefreshing = false
            }
        }
    }
    
    func fetchFriendsActivity() async {
        isLoading = true
        error = nil
        do {
            // Fetch friends' activity
            let friendsHistory = try await supabaseService.fetchFriendsListeningActivityAsync()
            
            // Fetch current user's activity
            var currentUserHistory: [ListeningHistory] = []
            if let currentUserID = try? await ProfileService.shared.getCurrentUserId() {
                currentUserHistory = try await supabaseService.fetchListeningHistory(userId: currentUserID, limit: 20)
            }
            
            // Combine and sort by timestamp
            let combinedActivities = (friendsHistory + currentUserHistory)
                .sorted { $0.timestamp > $1.timestamp }
            
            // Remove duplicates, keeping the first occurrence
            var uniqueActivities: [ListeningHistory] = []
            var seenIDs = Set<UUID>()
            for activity in combinedActivities {
                if !seenIDs.contains(activity.id) {
                    uniqueActivities.append(activity)
                    seenIDs.insert(activity.id)
                }
            }

            await MainActor.run {
                self.friendsActivity = uniqueActivities
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
                self.isLoading = false
            }
        }
    }
    
    func fetchRecentlyPlayedSpotify() async {
        isLoading = true
        error = nil
        do {
            let songs = try await appleMusicService.getRecentlyPlayed(limit: 20)
            await MainActor.run {
                self.recentlyPlayed = songs
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch recently played music from Spotify. \(error.localizedDescription)"
                self.isLoading = false
            }
        }
    }
    
    func requestAppleMusicAuth() async {
        appleMusicAuthStatus = .authorizing
        let status = await appleMusicService.authService.requestAuthorization()
        if status == .authorized {
            appleMusicAuthStatus = .authorized
        } else {
            self.error = "Apple Music authorization was not granted."
            appleMusicAuthStatus = .notAuthorized
        }
    }
    
    func refreshAll() async {
        isSyncing = true
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.fetchFriendsActivity() }
            group.addTask { await self.fetchRecentlyPlayed() }
        }
        isSyncing = false
    }
}

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @State private var showMyActivitySheet = false
    @State private var includeMyActivity = true
    @State private var showingAuthAlert = false
    @State private var showProfileEdit = false
    @State private var scrollOffset: CGFloat = 0
    
    private var filteredFriendsActivity: [ListeningHistory] {
        if includeMyActivity {
            return viewModel.friendsActivity
        }
        guard let currentUserID = viewModel.currentUserID else {
            return viewModel.friendsActivity // Don't filter if no user is logged in
        }
        return viewModel.friendsActivity.filter { $0.userId != currentUserID }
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
                    await viewModel.refreshAll()
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                Task {
                    await viewModel.refreshAll()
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
                
                if viewModel.isRefreshing && viewModel.recentlyPlayed.isEmpty {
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
            
            // Friends Activity Section
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Friends Activity")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Spacer()
                    Button(action: { showMyActivitySheet = true }) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 20))
                    }
                }
                .padding(.horizontal, 20)
                
                if viewModel.isLoading && viewModel.friendsActivity.isEmpty {
                    LoadingView()
                } else if let error = viewModel.error, viewModel.friendsActivity.isEmpty {
                    Text(error)
                } else if viewModel.friendsActivity.isEmpty {
                    Text("No friends activity yet. Add some friends to see what they're listening to!")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .padding(.horizontal, 20)
                } else {
                    let activities = filteredFriendsActivity
                    ForEach(activities) { activity in
                        friendsActivityRow(for: activity)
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
    private func friendsActivityRow(for activity: ListeningHistory) -> some View {
        if let userProfile = activity.user, let song = activity.song {
            let user = User(from: userProfile)
            NavigationLink(destination: FriendProfileView(userID: UUID(uuidString: user.id) ?? UUID())) {
                FriendsActivityRow(user: user, song: song, timestamp: activity.timestamp)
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

enum ProfileTab {
    case history, favorites, reviews
}

struct SongCardView: View {
    let song: Song
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let artworkURL = song.artworkURL {
                AsyncImage(url: artworkURL) { image in
                    image.resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 160, height: 160)
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .frame(width: 160, height: 160)
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 40))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 160, height: 160)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 40))
                            .foregroundColor(.gray.opacity(0.5))
                    )
            }
            
            Text(song.title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(.black)
                .lineLimit(1)
            
            Text(song.artist)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
                .lineLimit(1)
        }
        .frame(width: 160)
    }
}

struct FriendsActivityRow: View {
    let user: User
    let song: Song
    let timestamp: Date
    
    var body: some View {
        HStack(spacing: 16) {
            // User avatar
            if let avatarURLString = user.avatarUrl, let url = URL(string: avatarURLString) {
                AsyncImage(url: url) { image in
                    image.resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())
                } placeholder: {
                    Circle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 48, height: 48)
                }
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .frame(width: 48, height: 48)
                    .foregroundColor(.gray)
            }
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(user.username)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("listened to")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
                
                Text(song.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            // Timestamp
            Text(timestamp, style: .time)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.gray)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
}

struct MyActivitySheet: View {
    @Binding var includeMyActivity: Bool
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            Form {
                Toggle("Include My Activity", isOn: $includeMyActivity)
            }
            .navigationTitle("Filter Activity")
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}

struct LoadingView: View {
    @State private var isAnimating = false
    
    var body: some View {
        VStack(spacing: 16) {
            Circle()
                .trim(from: 0, to: 0.8)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [.blue, .purple, .blue]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .frame(width: 48, height: 48)
                .rotationEffect(Angle(degrees: isAnimating ? 360 : 0))
                .onAppear {
                    withAnimation(Animation.linear(duration: 1).repeatForever(autoreverses: false)) {
                        self.isAnimating = true
                    }
                }
            
            Text("Loading...")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.gray)
        }
    }
}

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct MyActivityView: View {
    @StateObject private var profileViewModel = ProfileViewModel()
    @State private var selectedTab: ProfileTab = .history
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        VStack {
            HStack {
                Button(action: { presentationMode.wrappedValue.dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.title2)
                }
                Spacer()
                Text("My Activity")
                    .font(.headline)
                Spacer()
            }
            .padding()
            
            if profileViewModel.isLoading {
                LoadingView()
            } else if let errorMessage = profileViewModel.errorMessage {
                Text(errorMessage)
            } else {
                List(profileViewModel.listeningHistory) { item in
                    if let song = item.song {
                        SongRow(song: song, timestamp: item.timestamp, source: item.source)
                    }
                }
            }
        }
        .onAppear {
            Task {
                await profileViewModel.fetchData()
            }
        }
        .navigationBarHidden(true)
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
    }
} 
