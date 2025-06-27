import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class DiscoverViewModel: ObservableObject {
    @Published var recommendations: [Song] = []
    @Published var trendingSongs: [Song] = []
    @Published var selectedGenre: String? = nil
    @Published var isLoading = false
    @Published var error: Error? = nil
    @Published var recentlyPlayed: [Song] = []
    @Published var friendSearchText: String = ""
    @Published var friendResults: [User] = []
    @Published var isSearchingFriends = false
    @Published var friendRequestStatus: [String: String] = [:] // 'none', 'requested', 'friends', 'loading'
    @Published var friendRequestSuccessMessage: String? = nil
    
    private let appleMusicService = AppleMusicService.shared
    private let supabaseService = SupabaseService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let userService = ProfileService.shared
    
    
    let genres = ["Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal", "All"]
    
    init() {
        Task {
            await refreshContent()
        }
    }
    
    func refreshContent() async {
        isLoading = true
        error = nil
        
        do {
            // Fetch recently played from Apple Music
            recentlyPlayed = try await appleMusicService.getRecentlyPlayed(limit: 20)
            
            // Fetch trending songs from Supabase
            await fetchTrendingSongs()
        } catch {
            self.error = error
        }
        
        isLoading = false
    }
    
    func selectGenre(_ genre: String?) {
        selectedGenre = genre
        Task {
            await fetchTrendingSongs()
        }
    }
    
    @MainActor
    private func fetchTrendingSongs() async {
        do {
            trendingSongs = try await supabaseService.fetchTrendingSongsAsync(genre: selectedGenre)
        } catch {
            self.error = error
        }
    }
    
    func searchFriends(query: String) {
        isSearchingFriends = true
        Task {
            friendResults = try await userService.searchUsers(query: query)
            // Optionally, fetch friend status for each result
            for user in friendResults {
                                    if let userUUID = UUID(uuidString: user.id),
                       let status = try? await FriendsService.shared.getFriendStatus(for: userUUID) {
                    friendRequestStatus[user.id] = status
                } else {
                    friendRequestStatus[user.id] = "none"
                }
            }
            isSearchingFriends = false
        }
    }
    
    func sendFriendRequest(for user: User) {
        friendRequestStatus[user.id] = "loading"
        Task {
            do {
                if let userUUID = UUID(uuidString: user.id) {
                    try await FriendsService.shared.sendFriendRequest(to: userUUID)
                    friendRequestStatus[user.id] = "requested"
                } else {
                    friendRequestStatus[user.id] = "none"
                }
            } catch {
                friendRequestStatus[user.id] = "none"
            }
        }
    }
}

struct DiscoverView: View {
    @StateObject private var viewModel = DiscoverViewModel()
    
    var body: some View {
        NavigationView {
            ScrollView {
                content
            }
            .navigationTitle("Discover")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        Task {
                            await viewModel.refreshContent()
                        }
                    }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .overlay {
                if viewModel.isLoading {
                    ProgressView()
                }
                if let message = viewModel.friendRequestSuccessMessage {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text(message)
                                .padding()
                                .background(Color.green.opacity(0.95))
                                .foregroundColor(.white)
                                .cornerRadius(12)
                                .shadow(radius: 8)
                            Spacer()
                        }
                        .padding(.bottom, 40)
                    }
                    .transition(.move(edge: .bottom))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            withAnimation {
                                viewModel.friendRequestSuccessMessage = nil
                            }
                        }
                    }
                }
            }
            .task {
                await viewModel.refreshContent()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            friendSearchBar
            friendResultsList
            if !viewModel.recentlyPlayed.isEmpty {
                RecommendationsSection(songs: viewModel.recentlyPlayed)
            }
            GenreSelector(selectedGenre: viewModel.selectedGenre) { genre in
                viewModel.selectGenre(genre)
            }
            if !viewModel.trendingSongs.isEmpty {
                TrendingSongsSection(songs: viewModel.trendingSongs)
            }
        }
        .padding()
    }

    private var friendSearchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Find Friends")
                .font(.headline)
            TextField("Search by username or name", text: $viewModel.friendSearchText)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .onChange(of: viewModel.friendSearchText) { newValue in
                    viewModel.searchFriends(query: newValue)
                }
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var friendResultsList: some View {
        if !viewModel.friendSearchText.isEmpty {
            if viewModel.isSearchingFriends {
                ProgressView().padding()
            } else if !viewModel.friendResults.isEmpty {
                ForEach(viewModel.friendResults) { user in
                    if let userUUID = UUID(uuidString: user.id) {
                        HStack {
                            if let url = URL(string: user.avatarUrl ?? "") {
                                AsyncImage(url: url) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color.gray
                                }
                                .frame(width: 44, height: 44)
                                .clipShape(Circle())
                            } else {
                                Image(systemName: "person.circle")
                                    .resizable()
                                    .frame(width: 44, height: 44)
                                    .foregroundColor(.gray)
                            }
                            VStack(alignment: .leading) {
                                Text(user.displayName ?? user.username)
                                    .font(.body)
                                Text("@\(user.username)")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            Spacer()
                            if viewModel.friendRequestStatus[user.id] == "friends" {
                                Text("Friends")
                                    .font(.caption)
                                    .foregroundColor(.green)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.green.opacity(0.1))
                                    .cornerRadius(8)
                            } else if viewModel.friendRequestStatus[user.id] == "requested" {
                                Text("Requested")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.orange.opacity(0.1))
                                    .cornerRadius(8)
                            } else {
                                Button(action: { viewModel.sendFriendRequest(for: user) }) {
                                    if viewModel.friendRequestStatus[user.id] == "loading" {
                                        ProgressView()
                                            .frame(width: 20, height: 20)
                                    } else {
                                        Text("Add Friend")
                                            .font(.caption)
                                            .foregroundColor(.blue)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.blue.opacity(0.1))
                                            .cornerRadius(8)
                                    }
                                }
                                .disabled(viewModel.friendRequestStatus[user.id] == "loading")
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            } else {
                Text("No users found.")
                    .foregroundColor(.gray)
                    .padding(.horizontal)
            }
        }
    }
}

struct RecommendationsSection: View {
    let songs: [Song]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recommended for You")
                .font(.title2)
                .fontWeight(.bold)
                .padding(.horizontal)
            
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 15) {
                    ForEach(songs) { song in
                        SongCard(song: song)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct GenreSelector: View {
    let selectedGenre: String?
    let action: (String?) -> Void
    
    private let genres = ["All", "Pop", "Rock", "Hip-Hop", "Electronic", "R&B", "Country", "Jazz", "Classical", "Indie", "Metal"]
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(genres, id: \.self) { genre in
                    GenreButton(genre: genre, isSelected: genre == selectedGenre) {
                        action(genre == "All" ? nil : genre)
                    }
                }
            }
            .padding(.horizontal)
        }
    }
}

struct TrendingSongsSection: View {
    let songs: [Song]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Trending Songs")
                .font(.title2)
                .fontWeight(.bold)
                .padding(.horizontal)
            
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 15) {
                    ForEach(songs) { song in
                        TrendingSongRow(index: 0, song: song)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct GenreButton: View {
    let genre: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(genre)
                .font(.subheadline)
                .fontWeight(isSelected ? .semibold : .regular)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isSelected ? Color.purple : Color.gray.opacity(0.1))
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(20)
        }
    }
}

struct TrendingSongRow: View {
    let index: Int
    let song: Song
    
    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray
            }
            .frame(width: 60, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.headline)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Text("#\(index + 1)")
                .font(.headline)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal)
    }
}

#Preview {
    DiscoverView()
        .environmentObject(AuthViewModel())
} 
