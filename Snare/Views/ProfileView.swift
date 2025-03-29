import SwiftUI
import Charts
import Combine
import UIKit  // For UICollectionView if needed

#if canImport(UIKit)
import UIKit
#endif

class ProfileViewModel: ObservableObject, @unchecked Sendable {
    @Published var user: User?
    @Published var listeningHistory: [ListeningHistoryEntry] = []
    @Published var listeningStats: ListeningStats?
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    func loadUserProfile() {
        isLoading = true
        error = nil
        
        // In a real app, we would use Combine cancellables properly
        Task {
            do {
                let user = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchCurrentUserProfile()
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            }
                        }, receiveValue: { value in
                            continuation.resume(returning: value)
                        })
                        .store(in: &self.cancellables)
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.user = user
                    self?.loadListeningHistory(userID: user.id)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
    
    private func loadListeningHistory(userID: String) {
        Task {
            do {
                let history = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchUserListeningHistory(userID: userID)
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            }
                        }, receiveValue: { value in
                            continuation.resume(returning: value)
                        })
                        .store(in: &self.cancellables)
                }
                
                // Generate mock stats since we don't have a real endpoint for this
                let stats = self.generateMockStats(from: history)
                
                DispatchQueue.main.async { [weak self] in
                    self?.listeningHistory = history
                    self?.listeningStats = stats
                    self?.isLoading = false
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
    
    // This would be handled by the backend in a real app
    private func generateMockStats(from history: [ListeningHistoryEntry]) -> ListeningStats {
        var artistCounts: [String: Int] = [:]
        var songCounts: [String: (String, String, Int)] = [:] // id: (title, artist, count)
        var genreCounts: [String: Int] = [:]
        var totalTime: TimeInterval = 0
        
        for entry in history {
            guard let song = entry.song else { continue }
            
            // Count artists
            artistCounts[song.artist, default: 0] += 1
            
            // Count songs
            if let existing = songCounts[song.id] {
                songCounts[song.id] = (existing.0, existing.1, existing.2 + 1)
            } else {
                songCounts[song.id] = (song.title, song.artist, 1)
            }
            
            // Count genres
            genreCounts[song.genre, default: 0] += 1
            
            // Sum up listening time
            totalTime += song.duration
        }
        
        // Convert to arrays and sort
        let topArtists = artistCounts.map { ArtistStat(artistName: $0.key, playCount: $0.value) }
            .sorted { $0.playCount > $1.playCount }
            .prefix(5)
        
        let topSongs = songCounts.map { SongStat(songID: $0.key, title: $0.value.0, artist: $0.value.1, playCount: $0.value.2) }
            .sorted { $0.playCount > $1.playCount }
            .prefix(5)
        
        let topGenres = genreCounts.map { GenreStat(genre: $0.key, playCount: $0.value) }
            .sorted { $0.playCount > $1.playCount }
            .prefix(5)
        
        return ListeningStats(
            topArtists: Array(topArtists),
            topSongs: Array(topSongs),
            topGenres: Array(topGenres),
            totalListeningTime: totalTime,
            totalSongsPlayed: history.count
        )
    }
    
    func signOut() {
        Task {
            do {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    supabaseService.signOut()
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            } else {
                                continuation.resume(returning: ())
                            }
                        }, receiveValue: { _ in })
                        .store(in: &self.cancellables)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                }
            }
        }
    }
}

struct ProfileView: View {
    @StateObject private var viewModel = ProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    
    // Add a helper for creating system background colors
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // Set a clean light background
                Color(hex: "F8F8F8")
                    .ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    if viewModel.isLoading {
                        VStack {
                            ProgressView()
                                .padding()
                            Text("Loading profile...")
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let error = viewModel.error {
                        VStack {
                            Text("Error loading profile")
                                .font(.headline)
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                            Button("Retry") {
                                viewModel.loadUserProfile()
                            }
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                    } else {
                        VStack(spacing: 0) {
                            airbnbStyleProfileHeader
                            
                            VStack(alignment: .leading, spacing: 24) {
                                if let stats = viewModel.listeningStats {
                                    listeningStatsSummary(stats)
                                        .padding(.top, 20)
                                    
                                    if !stats.topArtists.isEmpty {
                                        topArtistsChart(stats.topArtists)
                                            .padding(.bottom, 20)
                                    }
                                    
                                    if !stats.topGenres.isEmpty {
                                        topGenresChart(stats.topGenres)
                                            .padding(.bottom, 20)
                                    }
                                    
                                    if !stats.topSongs.isEmpty {
                                        topSongsList(stats.topSongs)
                                            .padding(.bottom, 20)
                                    }
                                } else {
                                    Text("No listening statistics available")
                                        .foregroundColor(.gray)
                                        .padding()
                                }
                            
                                // Recent listening history
                                if !viewModel.listeningHistory.isEmpty {
                                    recentListensSection
                                        .padding(.bottom, 24)
                                }
                            }
                            
                            Spacer(minLength: 40)
                            
                            Button(action: {
                                authViewModel.signOut()
                            }) {
                                Text("Sign Out")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(
                                        LinearGradient(
                                            gradient: Gradient(colors: [Color.red.opacity(0.8), Color.red.opacity(0.6)]),
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .foregroundColor(.white)
                                    .cornerRadius(10)
                            }
                            .padding(.horizontal)
                            .padding(.bottom, 30)
                        }
                    }
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: {
                        // TODO: Navigate to settings
                    }) {
                        Image(systemName: "gear")
                    }
                }
            }
        }
        .onAppear {
            viewModel.loadUserProfile()
        }
    }
    
    // Airbnb-style profile header
    private var airbnbStyleProfileHeader: some View {
        VStack(spacing: 0) {
            // Header background
            ZStack(alignment: .bottom) {
                // Top gradient cover photo
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "6F5FF6"), Color(hex: "4F42E9")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 160)
                
                // Profile stats bar
                if let user = viewModel.user {
                    HStack(spacing: 0) {
                        Spacer()
                        
                        // Profile stats
                        HStack(spacing: 40) {
                            VStack(spacing: 4) {
                                Text("\(viewModel.listeningHistory.count)")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("Listens")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            VStack(spacing: 4) {
                                Text("27")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("Friends")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            VStack(spacing: 4) {
                                Text("6")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("Communities")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .background(Color.white)
                    .cornerRadius(20, corners: [.topLeft, .topRight])
                    .offset(y: 40)
                }
                
                // Profile image
                if let user = viewModel.user {
                    VStack {
                        if let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
                            AsyncImage(url: url) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color.gray.opacity(0.3)
                            }
                            .frame(width: 110, height: 110)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: 4)
                            )
                            .background(
                                Circle()
                                    .fill(Color.white)
                                    .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                            )
                        } else {
                            Circle()
                                .fill(Color.gray.opacity(0.2))
                                .frame(width: 110, height: 110)
                                .overlay(
                                    Image(systemName: "person.fill")
                                        .resizable()
                                        .scaledToFit()
                                        .padding(30)
                                        .foregroundColor(.gray)
                                )
                                .overlay(
                                    Circle()
                                        .stroke(Color.white, lineWidth: 4)
                                )
                                .background(
                                    Circle()
                                        .fill(Color.white)
                                        .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                                )
                        }
                        
                        Spacer()
                    }
                    .offset(y: 55)
                    .zIndex(1)
                }
            }
            
            // Profile info section
            VStack(spacing: 4) {
                if let user = viewModel.user {
                    // User info
                    Text(user.displayName ?? user.username)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.primary)
                        .padding(.top, 60)
                    
                    Text("@\(user.username)")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .padding(.bottom, 8)
                    
                    if let bio = user.bio {
                        Text(bio)
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 12)
                    }
                    
                    // Action buttons
                    HStack(spacing: 16) {
                        Button(action: {
                            // TODO: Edit profile
                        }) {
                            Text("Edit Profile")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                                .frame(height: 44)
                                .frame(maxWidth: .infinity)
                                .background(Color(hex: "4F42E9"))
                                .cornerRadius(22)
                        }
                        
                        Button(action: {
                            // TODO: Share profile
                        }) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Color(hex: "4F42E9"))
                                .frame(width: 44, height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 22)
                                        .stroke(Color(hex: "4F42E9"), lineWidth: 1.5)
                                )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 20)
                }
            }
            .background(Color.white)
            .cornerRadius(20, corners: [.bottomLeft, .bottomRight])
        }
    }
    
    private var recentListensSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Recent Listens")
                    .font(.title2)
                    .fontWeight(.bold)
                
                Spacer()
                
                Text("See All")
                    .font(.subheadline)
                    .foregroundColor(Color(hex: "4F42E9"))
            }
            .padding(.horizontal)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(viewModel.listeningHistory.prefix(5)) { entry in
                        if let song = entry.song {
                            VStack(alignment: .leading, spacing: 8) {
                                // Album art with shadow and rounded corners
                                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    ZStack {
                                        Color.gray.opacity(0.2)
                                        Image(systemName: "music.note")
                                            .font(.largeTitle)
                                            .foregroundColor(.gray)
                                    }
                                }
                                .frame(width: 140, height: 140)
                                .cornerRadius(8)
                                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                                
                                // Song details
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(song.title)
                                        .font(.headline)
                                        .lineLimit(1)
                                    
                                    Text(song.artist)
                                        .font(.subheadline)
                                        .foregroundColor(.gray)
                                        .lineLimit(1)
                                    
                                    Text(formatTimeAgo(entry.timestamp))
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                .frame(width: 140)
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }
    
    private func listeningStatsSummary(_ stats: ListeningStats) -> some View {
        HStack(spacing: 20) {
            StatCard(
                value: stats.totalSongsPlayed,
                label: "Songs Played",
                icon: "music.note.list",
                gradient: Gradient(colors: [Color.purple, Color.blue])
            )
            
            StatCard2(
                value: formatDuration(stats.totalListeningTime),
                label: "Hours Listened",
                icon: "headphones",
                gradient: Gradient(colors: [Color.pink, Color.orange])
            )
        }
        .padding(.horizontal)
    }
    
    private func topArtistsChart(_ artists: [ArtistStat]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "music.mic")
                    .foregroundColor(.purple)
                
                Text("Top Artists")
                    .font(.headline)
                
                Spacer()
            }
            .padding(.horizontal)
            
            // Fallback code only - removing the iOS 16 condition
            VStack(spacing: 12) {
                ForEach(artists) { artist in
                    HStack {
                        Text(artist.artistName)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        
                        Spacer()
                        
                        Text("\(artist.playCount) plays")
                            .font(.caption)
                            .foregroundColor(.gray)
                            .padding(.trailing, 8)
                        
                        // Custom bar visualization
                        GeometryReader { geometry in
                            let maxWidth = geometry.size.width
                            let barWidth = CGFloat(artist.playCount) / CGFloat(artists[0].playCount) * maxWidth
                            
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [.purple, .blue]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: barWidth, height: 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(width: 100, height: 10)
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal)
                }
            }
            .padding()
            .background(secondarySystemBackground.opacity(0.7))
            .cornerRadius(16)
            .padding(.horizontal)
        }
    }
    
    private func topGenresChart(_ genres: [GenreStat]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "guitars")
                    .foregroundColor(.orange)
                
                Text("Top Genres")
                    .font(.headline)
                
                Spacer()
            }
            .padding(.horizontal)
            
            // Fallback code only - removing the iOS 16 condition
            GeometryReader { geometry in
                let totalCount = genres.reduce(0) { $0 + $1.playCount }
                let colors: [Color] = [.purple, .blue, .pink, .orange, .green]
                
                ZStack {
                    ForEach(Array(genres.enumerated()), id: \.element.id) { index, genre in
                        Circle()
                            .trim(from: 0, to: CGFloat(genre.playCount) / CGFloat(totalCount))
                            .stroke(colors[index % colors.count], lineWidth: 30)
                            .rotationEffect(.degrees(-90))
                            .scaleEffect(0.85)
                    }
                    
                    Circle()
                        .fill(systemBackground)
                        .scaleEffect(0.65)
                    
                    VStack {
                        Text("\(totalCount)")
                            .font(.system(size: 24, weight: .bold))
                        Text("Total Plays")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                
                // Legend
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(genres.enumerated()), id: \.element.id) { index, genre in
                        HStack {
                            Circle()
                                .fill(colors[index % colors.count])
                                .frame(width: 12, height: 12)
                            
                            Text(genre.genre)
                                .font(.caption)
                            
                            Spacer()
                            
                            Text("\(genre.playCount) plays")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
                .frame(width: geometry.size.width * 0.45)
                .offset(x: geometry.size.width * 0.5, y: geometry.size.height * 0.25)
            }
            .frame(height: 220)
            .padding()
            .background(secondarySystemBackground.opacity(0.7))
            .cornerRadius(16)
            .padding(.horizontal)
        }
    }
    
    private func topSongsList(_ songs: [SongStat]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "music.note")
                    .foregroundColor(.pink)
                
                Text("Top Songs")
                    .font(.headline)
                
                Spacer()
            }
            .padding(.horizontal)
            
            VStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    HStack(spacing: 16) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(width: 28, height: 28)
                            .background(
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            gradient: Gradient(colors: [.purple, .blue]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                        
                        VStack(alignment: .leading) {
                            Text(song.title)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            
                            Text(song.artist)
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing) {
                            Text("\(song.playCount)")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            
                            Text("plays")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal)
                    
                    if index < songs.count - 1 {
                        Divider()
                            .padding(.horizontal)
                    }
                }
            }
            .background(secondarySystemBackground.opacity(0.7))
            .cornerRadius(16)
            .padding(.horizontal)
        }
    }
    
    // Helper functions
    private func formatTimeAgo(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Today " + formatter.string(from: date)
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d h:mm a"
            return formatter.string(from: date)
        }
    }
    
    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds / 3600)
        return "\(hours)"
    }
}

struct StatCard: View {
    let value: Int
    let label: String
    let icon: String
    let gradient: Gradient
    
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: gradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 48, height: 48)
                
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(.white)
            }
            
            Text("\(value)")
                .font(.system(size: 32, weight: .bold))
                .foregroundColor(.primary)
            
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
}

struct StatCard2: View {
    let value: String
    let label: String
    let icon: String
    let gradient: Gradient
    
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: gradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 48, height: 48)
                
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(.white)
            }
            
            Text(value)
                .font(.system(size: 32, weight: .bold))
                .foregroundColor(.primary)
            
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
}

extension Color {
    static var random: Color {
        let colors: [Color] = [.red, .blue, .green, .orange, .purple, .pink, .yellow, .teal]
        return colors.randomElement() ?? .blue
    }
}

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
}

// Friend Profile View for navigating to from the HomeView
struct FriendProfileView: View {
    let userID: String
    @StateObject private var viewModel = FriendProfileViewModel()
    @Environment(\.presentationMode) var presentationMode
    @State private var showingMessageView = false
    
    var body: some View {
        ZStack {
            // Set a clean light background
            Color(hex: "F8F8F8")
                .ignoresSafeArea()
            
            ScrollView(showsIndicators: false) {
                if viewModel.isLoading {
                    VStack {
                        ProgressView()
                            .padding()
                        Text("Loading profile...")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = viewModel.error {
                    VStack {
                        Text("Error loading profile")
                            .font(.headline)
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                        Button("Retry") {
                            viewModel.loadUserProfile(userID: userID)
                        }
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 0) {
                        friendProfileHeader
                        
                        VStack(alignment: .leading, spacing: 24) {
                            if let stats = viewModel.listeningStats {
                                listeningStatsSummary(stats)
                                    .padding(.top, 20)
                                
                                if !stats.topArtists.isEmpty {
                                    topArtistsChart(stats.topArtists)
                                        .padding(.bottom, 20)
                                }
                                
                                if !stats.topGenres.isEmpty {
                                    topGenresChart(stats.topGenres)
                                        .padding(.bottom, 20)
                                }
                                
                                if !stats.topSongs.isEmpty {
                                    topSongsList(stats.topSongs)
                                        .padding(.bottom, 20)
                                }
                            } else {
                                Text("No listening statistics available")
                                    .foregroundColor(.gray)
                                    .padding()
                            }
                                
                            // Recent listening history
                            if !viewModel.listeningHistory.isEmpty {
                                recentListensSection
                                    .padding(.bottom, 24)
                            }
                        }
                        
                        Spacer(minLength: 40)
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.primary)
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        // Report or block options
                    }) {
                        Image(systemName: "ellipsis")
                            .foregroundColor(.primary)
                    }
                }
            }
            .sheet(isPresented: $showingMessageView) {
                if let user = viewModel.user {
                    DirectMessageView(otherUser: user)
                }
            }
        }
        .onAppear {
            viewModel.loadUserProfile(userID: userID)
        }
    }
    
    // Airbnb-style profile header for friend
    private var friendProfileHeader: some View {
        VStack(spacing: 0) {
            // Header background
            ZStack(alignment: .bottom) {
                // Top gradient cover photo
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "6F5FF6"), Color(hex: "4F42E9")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 160)
                
                // Profile stats bar
                if let user = viewModel.user {
                    HStack(spacing: 0) {
                        Spacer()
                        
                        // Profile stats
                        HStack(spacing: 40) {
                            VStack(spacing: 4) {
                                Text("\(viewModel.listeningHistory.count)")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("Listens")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            VStack(spacing: 4) {
                                Text("27")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("Friends")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            VStack(spacing: 4) {
                                Text("6")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text("Communities")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .background(Color.white)
                    .cornerRadius(20, corners: [.topLeft, .topRight])
                    .offset(y: 40)
                }
                
                // Profile image
                if let user = viewModel.user {
                    VStack {
                        if let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
                            AsyncImage(url: url) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color.gray.opacity(0.3)
                            }
                            .frame(width: 110, height: 110)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: 4)
                            )
                            .background(
                                Circle()
                                    .fill(Color.white)
                                    .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                            )
                        } else {
                            Circle()
                                .fill(Color.gray.opacity(0.2))
                                .frame(width: 110, height: 110)
                                .overlay(
                                    Image(systemName: "person.fill")
                                        .resizable()
                                        .scaledToFit()
                                        .padding(30)
                                        .foregroundColor(.gray)
                                )
                                .overlay(
                                    Circle()
                                        .stroke(Color.white, lineWidth: 4)
                                )
                                .background(
                                    Circle()
                                        .fill(Color.white)
                                        .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                                )
                        }
                        
                        Spacer()
                    }
                    .offset(y: 55)
                    .zIndex(1)
                }
            }
            
            // Profile info section
            VStack(spacing: 4) {
                if let user = viewModel.user {
                    // User info
                    Text(user.displayName ?? user.username)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.primary)
                        .padding(.top, 60)
                    
                    Text("@\(user.username)")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .padding(.bottom, 8)
                    
                    if let bio = user.bio {
                        Text(bio)
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 12)
                    }
                    
                    // Action buttons - for friends these are different
                    HStack(spacing: 16) {
                        Button(action: {
                            showingMessageView = true
                        }) {
                            HStack {
                                Image(systemName: "message.fill")
                                    .font(.system(size: 14))
                                
                                Text("Message")
                                    .font(.system(size: 16, weight: .medium))
                            }
                            .foregroundColor(.white)
                            .frame(height: 44)
                            .frame(maxWidth: .infinity)
                            .background(Color(hex: "4F42E9"))
                            .cornerRadius(22)
                        }
                        
                        Button(action: {
                            // Add friend action
                        }) {
                            Image(systemName: "person.badge.plus")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Color(hex: "4F42E9"))
                                .frame(width: 44, height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 22)
                                        .stroke(Color(hex: "4F42E9"), lineWidth: 1.5)
                                )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 20)
                }
            }
            .background(Color.white)
            .cornerRadius(20, corners: [.bottomLeft, .bottomRight])
        }
    }
    
    // Reuse these functions from ProfileView with slight modifications
    private func listeningStatsSummary(_ stats: ListeningStats) -> some View {
        HStack(spacing: 20) {
            StatCard(
                value: stats.totalSongsPlayed,
                label: "Songs Played",
                icon: "music.note.list",
                gradient: Gradient(colors: [Color(hex: "6F5FF6"), Color(hex: "4F42E9")])
            )
            
            StatCard2(
                value: formatDuration(stats.totalListeningTime),
                label: "Hours Listened",
                icon: "headphones",
                gradient: Gradient(colors: [Color.pink, Color.orange])
            )
        }
        .padding(.horizontal)
    }
    
    private var recentListensSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Recent Listens")
                    .font(.title2)
                    .fontWeight(.bold)
                
                Spacer()
                
                Text("See All")
                    .font(.subheadline)
                    .foregroundColor(Color(hex: "4F42E9"))
            }
            .padding(.horizontal)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(viewModel.listeningHistory.prefix(5)) { entry in
                        if let song = entry.song {
                            VStack(alignment: .leading, spacing: 8) {
                                // Album art with shadow and rounded corners
                                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    ZStack {
                                        Color.gray.opacity(0.2)
                                        Image(systemName: "music.note")
                                            .font(.largeTitle)
                                            .foregroundColor(.gray)
                                    }
                                }
                                .frame(width: 140, height: 140)
                                .cornerRadius(8)
                                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                                
                                // Song details
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(song.title)
                                        .font(.headline)
                                        .lineLimit(1)
                                    
                                    Text(song.artist)
                                        .font(.subheadline)
                                        .foregroundColor(.gray)
                                        .lineLimit(1)
                                    
                                    Text(formatTimeAgo(entry.timestamp))
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                .frame(width: 140)
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }
    
    private func topArtistsChart(_ artists: [ArtistStat]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "music.mic")
                    .foregroundColor(Color(hex: "6F5FF6"))
                
                Text("Top Artists")
                    .font(.headline)
                
                Spacer()
            }
            .padding(.horizontal)
            
            VStack(spacing: 12) {
                ForEach(artists) { artist in
                    HStack {
                        Text(artist.artistName)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        
                        Spacer()
                        
                        Text("\(artist.playCount) plays")
                            .font(.caption)
                            .foregroundColor(.gray)
                            .padding(.trailing, 8)
                        
                        // Custom bar visualization
                        GeometryReader { geometry in
                            let maxWidth = geometry.size.width
                            let barWidth = CGFloat(artist.playCount) / CGFloat(artists[0].playCount) * maxWidth
                            
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color(hex: "6F5FF6"), Color(hex: "4F42E9")]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: barWidth, height: 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(width: 100, height: 10)
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal)
                }
            }
            .padding()
            .background(Color.white)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            .padding(.horizontal)
        }
    }
    
    private func topGenresChart(_ genres: [GenreStat]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "guitars")
                    .foregroundColor(.orange)
                
                Text("Top Genres")
                    .font(.headline)
                
                Spacer()
            }
            .padding(.horizontal)
            
            // Fallback code only - removing the iOS 16 condition
            GeometryReader { geometry in
                let totalCount = genres.reduce(0) { $0 + $1.playCount }
                let colors: [Color] = [
                    Color(hex: "6F5FF6"),
                    Color(hex: "4F42E9"),
                    Color(hex: "FF6B6B"),
                    Color(hex: "FFB762"),
                    Color(hex: "33D6A6")
                ]
                
                ZStack {
                    ForEach(Array(genres.enumerated()), id: \.element.id) { index, genre in
                        Circle()
                            .trim(from: 0, to: CGFloat(genre.playCount) / CGFloat(totalCount))
                            .stroke(colors[index % colors.count], lineWidth: 30)
                            .rotationEffect(.degrees(-90))
                            .scaleEffect(0.85)
                    }
                    
                    Circle()
                        .fill(Color.white)
                        .scaleEffect(0.65)
                    
                    VStack {
                        Text("\(totalCount)")
                            .font(.system(size: 24, weight: .bold))
                        Text("Total Plays")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                
                // Legend
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(genres.enumerated()), id: \.element.id) { index, genre in
                        HStack {
                            Circle()
                                .fill(colors[index % colors.count])
                                .frame(width: 12, height: 12)
                            
                            Text(genre.genre)
                                .font(.caption)
                            
                            Spacer()
                            
                            Text("\(genre.playCount) plays")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
                .frame(width: geometry.size.width * 0.45)
                .offset(x: geometry.size.width * 0.5, y: geometry.size.height * 0.25)
            }
            .frame(height: 220)
            .padding()
            .background(Color.white)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            .padding(.horizontal)
        }
    }
    
    private func topSongsList(_ songs: [SongStat]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "music.note")
                    .foregroundColor(.pink)
                
                Text("Top Songs")
                    .font(.headline)
                
                Spacer()
            }
            .padding(.horizontal)
            
            VStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    HStack(spacing: 16) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(width: 28, height: 28)
                            .background(
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            gradient: Gradient(colors: [Color(hex: "6F5FF6"), Color(hex: "4F42E9")]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                        
                        VStack(alignment: .leading) {
                            Text(song.title)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            
                            Text(song.artist)
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing) {
                            Text("\(song.playCount)")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            
                            Text("plays")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal)
                    
                    if index < songs.count - 1 {
                        Divider()
                            .padding(.horizontal)
                    }
                }
            }
            .background(Color.white)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            .padding(.horizontal)
        }
    }
    
    // Helper functions
    private func formatTimeAgo(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.dateFormat = "h:mm a"
            return "Today " + formatter.string(from: date)
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM d h:mm a"
            return formatter.string(from: date)
        }
    }
    
    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds / 3600)
        return "\(hours)"
    }
}

// ViewModel for FriendProfileView
class FriendProfileViewModel: ObservableObject {
    @Published var user: User?
    @Published var listeningHistory: [ListeningHistoryEntry] = []
    @Published var listeningStats: ListeningStats?
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    func loadUserProfile(userID: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                let user = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchUserProfile(userID: userID)
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            }
                        }, receiveValue: { value in
                            continuation.resume(returning: value)
                        })
                        .store(in: &self.cancellables)
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.user = user
                    self?.loadListeningHistory(userID: user.id)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
    
    private func loadListeningHistory(userID: String) {
        Task {
            do {
                let history = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchUserListeningHistory(userID: userID)
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            }
                        }, receiveValue: { value in
                            continuation.resume(returning: value)
                        })
                        .store(in: &self.cancellables)
                }
                
                // Generate mock stats like in ProfileViewModel
                let stats = self.generateMockStats(from: history)
                
                DispatchQueue.main.async { [weak self] in
                    self?.listeningHistory = history
                    self?.listeningStats = stats
                    self?.isLoading = false
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
    
    // This would be handled by the backend in a real app
    private func generateMockStats(from history: [ListeningHistoryEntry]) -> ListeningStats {
        var artistCounts: [String: Int] = [:]
        var songCounts: [String: (String, String, Int)] = [:] // id: (title, artist, count)
        var genreCounts: [String: Int] = [:]
        var totalTime: TimeInterval = 0
        
        for entry in history {
            guard let song = entry.song else { continue }
            
            // Count artists
            artistCounts[song.artist, default: 0] += 1
            
            // Count songs
            if let existing = songCounts[song.id] {
                songCounts[song.id] = (existing.0, existing.1, existing.2 + 1)
            } else {
                songCounts[song.id] = (song.title, song.artist, 1)
            }
            
            // Count genres
            genreCounts[song.genre, default: 0] += 1
            
            // Sum up listening time
            totalTime += song.duration
        }
        
        // Convert to arrays and sort
        let topArtists = artistCounts.map { ArtistStat(artistName: $0.key, playCount: $0.value) }
            .sorted { $0.playCount > $1.playCount }
            .prefix(5)
        
        let topSongs = songCounts.map { SongStat(songID: $0.key, title: $0.value.0, artist: $0.value.1, playCount: $0.value.2) }
            .sorted { $0.playCount > $1.playCount }
            .prefix(5)
        
        let topGenres = genreCounts.map { GenreStat(genre: $0.key, playCount: $0.value) }
            .sorted { $0.playCount > $1.playCount }
            .prefix(5)
        
        return ListeningStats(
            topArtists: Array(topArtists),
            topSongs: Array(topSongs),
            topGenres: Array(topGenres),
            totalListeningTime: totalTime,
            totalSongsPlayed: history.count
        )
    }
} 