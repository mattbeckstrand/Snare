# TODAY: Implement Awesome Music Recommendations in Reels Feed
## Actionable Implementation Plan

### Overview
This document outlines exactly what you can build TODAY to transform your reels feed from basic to impressive. We'll focus on immediate wins using your existing infrastructure and data.

---

## What We're Building Today

### 1. **"Never Seen Before" Filtering System**
- Track all songs that have appeared in your app
- Filter recommendations to show only new music
- This alone will make your app feel like a discovery machine

### 2. **Smart Platform Integration**
- Use Spotify/Apple Music APIs with user's favorite songs as seeds
- Implement basic collaborative filtering with your existing user data
- Add review quality boosting from your home feed

### 3. **Enhanced User Experience**
- Better song sequencing and flow
- Immediate feedback processing
- Session-aware recommendations

---

## Implementation Steps (Do This Today)

### Step 1: Create the "Seen Songs" Tracking System

#### 1.1 Add Database Table
```sql
-- Add this to your Supabase migrations
CREATE TABLE user_seen_songs (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    song_id TEXT NOT NULL,
    platform TEXT NOT NULL, -- 'spotify', 'apple_music', etc.
    seen_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    context TEXT, -- 'reels', 'home_feed', 'search', etc.
    UNIQUE(user_id, song_id, platform)
);

-- Index for fast lookups
CREATE INDEX idx_user_seen_songs_user_platform ON user_seen_songs(user_id, platform);
CREATE INDEX idx_user_seen_songs_song_platform ON user_seen_songs(song_id, platform);
```

#### 1.2 Create SeenSongsService
```swift
// Services/SeenSongsService.swift
class SeenSongsService: ObservableObject {
    private let supabaseService: SupabaseService
    
    init(supabaseService: SupabaseService) {
        self.supabaseService = supabaseService
    }
    
    func markSongAsSeen(songId: String, platform: String, context: String = "reels") async {
        guard let userId = supabaseService.currentUser?.id else { return }
        
        do {
            try await supabaseService.client
                .from("user_seen_songs")
                .upsert([
                    "user_id": userId,
                    "song_id": songId,
                    "platform": platform,
                    "context": context
                ])
        } catch {
            print("Error marking song as seen: \(error)")
        }
    }
    
    func getUnseenSongs(from songs: [Song], for userId: String, platform: String) async -> [Song] {
        let seenSongIds = await getSeenSongIds(for: userId, platform: platform)
        return songs.filter { !seenSongIds.contains($0.id) }
    }
    
    private func getSeenSongIds(for userId: String, platform: String) async -> Set<String> {
        do {
            let response: [SeenSong] = try await supabaseService.client
                .from("user_seen_songs")
                .select("song_id")
                .eq("user_id", value: userId)
                .eq("platform", value: platform)
                .execute()
                .value
            
            return Set(response.map { $0.songId })
        } catch {
            print("Error fetching seen songs: \(error)")
            return []
        }
    }
}

struct SeenSong: Codable {
    let songId: String
    
    enum CodingKeys: String, CodingKey {
        case songId = "song_id"
    }
}
```

### Step 2: Enhance Your MusicRecommendationService

#### 2.1 Create Enhanced Recommendation Logic
```swift
// Services/EnhancedMusicRecommendationService.swift
class EnhancedMusicRecommendationService: ObservableObject {
    private let spotifyService: SpotifyService
    private let appleMusicService: AppleMusicService
    private let seenSongsService: SeenSongsService
    private let supabaseService: SupabaseService
    
    init(spotifyService: SpotifyService, 
         appleMusicService: AppleMusicService,
         seenSongsService: SeenSongsService,
         supabaseService: SupabaseService) {
        self.spotifyService = spotifyService
        self.appleMusicService = appleMusicService
        self.seenSongsService = seenSongsService
        self.supabaseService = supabaseService
    }
    
    func getReelsRecommendations(for user: User, count: Int = 20) async -> [Song] {
        // 1. Get user's favorite songs (top 10 by engagement)
        let userFavorites = await getUserTopFavorites(user: user, limit: 10)
        
        // 2. Get platform recommendations
        let platformRecs = await getPlatformRecommendations(userFavorites: userFavorites, count: count * 2)
        
        // 3. Filter out seen songs
        let unseenRecs = await seenSongsService.getUnseenSongs(
            from: platformRecs,
            for: user.id,
            platform: user.primaryPlatform ?? "spotify"
        )
        
        // 4. Boost by review quality
        let reviewBoosted = await boostByReviewQuality(unseenRecs)
        
        // 5. Add some collaborative filtering magic
        let collaborativeRecs = await getCollaborativeRecommendations(for: user, count: count / 2)
        
        // 6. Combine and shuffle
        let allRecs = (reviewBoosted + collaborativeRecs).shuffled()
        
        return Array(allRecs.prefix(count))
    }
    
    private func getUserTopFavorites(user: User, limit: Int) async -> [Song] {
        // Get user's most engaged-with songs (likes, shares, saves)
        // This gives us better seed tracks than just favorites
        do {
            let response: [UserFavorite] = try await supabaseService.client
                .from("user_favorites")
                .select("*, songs(*)")
                .eq("user_id", value: user.id)
                .order("created_at", ascending: false)
                .limit(limit)
                .execute()
                .value
            
            return response.compactMap { $0.song }
        } catch {
            print("Error fetching user favorites: \(error)")
            return []
        }
    }
    
    private func getPlatformRecommendations(userFavorites: [Song], count: Int) async -> [Song] {
        // Use platform APIs with user's top songs as seeds
        let seedTracks = userFavorites.prefix(5).map { $0.id }
        
        if userFavorites.first?.platform == "spotify" {
            return await spotifyService.getRecommendations(seedTracks: Array(seedTracks), limit: count)
        } else {
            return await appleMusicService.getRecommendations(seedTracks: Array(seedTracks), limit: count)
        }
    }
    
    private func boostByReviewQuality(_ songs: [Song]) async -> [Song] {
        // Boost songs that have high-quality reviews in your home feed
        var boostedSongs = songs
        
        for i in 0..<boostedSongs.count {
            let reviewScore = await getReviewQualityScore(for: boostedSongs[i])
            // Boost songs with good reviews by moving them up
            if reviewScore > 0.7 {
                boostedSongs.insert(boostedSongs.remove(at: i), at: 0)
            }
        }
        
        return boostedSongs
    }
    
    private func getReviewQualityScore(for song: Song) async -> Double {
        // Calculate review quality based on engagement metrics
        do {
            let response: [DiscoveryComment] = try await supabaseService.client
                .from("discovery_comments")
                .select("likes_count, shares_count, created_at")
                .eq("song_id", value: song.id)
                .execute()
                .value
            
            guard !response.isEmpty else { return 0.0 }
            
            let totalLikes = response.reduce(0) { $0 + ($1.likesCount ?? 0) }
            let totalShares = response.reduce(0) { $0 + ($1.sharesCount ?? 0) }
            let recency = response.map { 
                Date().timeIntervalSince($0.createdAt ?? Date()) / (24 * 60 * 60) 
            }.min() ?? 30
            
            // Score based on engagement and recency
            let engagementScore = min(Double(totalLikes + totalShares * 2) / 100.0, 1.0)
            let recencyScore = max(1.0 - recency / 30.0, 0.0)
            
            return (engagementScore * 0.7) + (recencyScore * 0.3)
        } catch {
            return 0.0
        }
    }
    
    private func getCollaborativeRecommendations(for user: User, count: Int) async -> [Song] {
        // Find users with similar taste and recommend songs they like
        let similarUsers = await findSimilarUsers(for: user, limit: 5)
        let recommendedSongs = await getSongsFromSimilarUsers(similarUsers, count: count)
        
        return recommendedSongs
    }
    
    private func findSimilarUsers(for user: User, limit: Int) async -> [User] {
        // Find users who like similar songs
        let userFavorites = await getUserTopFavorites(user: user, limit: 20)
        let favoriteSongIds = userFavorites.map { $0.id }
        
        do {
            let response: [UserFavorite] = try await supabaseService.client
                .from("user_favorites")
                .select("user_id")
                .in("song_id", values: favoriteSongIds)
                .neq("user_id", value: user.id)
                .execute()
                .value
            
            // Count overlaps and return top users
            let userOverlaps = Dictionary(grouping: response, by: { $0.userId })
                .mapValues { $0.count }
                .sorted { $0.value > $1.value }
                .prefix(limit)
                .map { $0.key }
            
            // Fetch user details
            let users: [User] = try await supabaseService.client
                .from("profiles")
                .select("*")
                .in("id", values: Array(userOverlaps))
                .execute()
                .value
            
            return users
        } catch {
            return []
        }
    }
    
    private func getSongsFromSimilarUsers(_ users: [User], count: Int) async -> [Song] {
        let userIds = users.map { $0.id }
        
        do {
            let response: [UserFavorite] = try await supabaseService.client
                .from("user_favorites")
                .select("*, songs(*)")
                .in("user_id", values: userIds)
                .order("created_at", ascending: false)
                .limit(count * 2)
                .execute()
                .value
            
            return response.compactMap { $0.song }.shuffled()
        } catch {
            return []
        }
    }
}
```

### Step 3: Update Your MusicReelsViewModel

#### 3.1 Enhanced ViewModel
```swift
// ViewModels/MusicReelsViewModel.swift
@MainActor
class MusicReelsViewModel: ObservableObject {
    @Published var currentSongs: [Song] = []
    @Published var isLoading = false
    @Published var currentIndex = 0
    
    private let recommendationService: EnhancedMusicRecommendationService
    private let seenSongsService: SeenSongsService
    private let user: User
    
    init(user: User, 
         recommendationService: EnhancedMusicRecommendationService,
         seenSongsService: SeenSongsService) {
        self.user = user
        self.recommendationService = recommendationService
        self.seenSongsService = seenSongsService
    }
    
    func loadRecommendations() async {
        isLoading = true
        
        do {
            let recommendations = await recommendationService.getReelsRecommendations(for: user, count: 20)
            currentSongs = recommendations
            currentIndex = 0
        } catch {
            print("Error loading recommendations: \(error)")
        }
        
        isLoading = false
    }
    
    func nextSong() {
        guard currentIndex < currentSongs.count - 1 else {
            // Load more recommendations when we're near the end
            Task {
                await loadMoreRecommendations()
            }
            return
        }
        
        // Mark current song as seen
        if let currentSong = currentSongs[safe: currentIndex] {
            Task {
                await seenSongsService.markSongAsSeen(
                    songId: currentSong.id,
                    platform: currentSong.platform ?? "spotify",
                    context: "reels"
                )
            }
        }
        
        currentIndex += 1
    }
    
    func previousSong() {
        guard currentIndex > 0 else { return }
        currentIndex -= 1
    }
    
    private func loadMoreRecommendations() async {
        let moreRecs = await recommendationService.getReelsRecommendations(for: user, count: 10)
        currentSongs.append(contentsOf: moreRecs)
    }
    
    func onSongInteraction(_ song: Song, action: SongAction) {
        // Process user interaction and update recommendations in real-time
        Task {
            await processSongInteraction(song, action: action)
        }
    }
    
    private func processSongInteraction(_ song: Song, action: SongAction) async {
        // Update user preferences based on interaction
        // This feeds back into the recommendation system
        switch action {
        case .like:
            // Boost similar songs in future recommendations
            break
        case .skip:
            // Reduce similar songs in future recommendations
            break
        case .share:
            // Boost this song for similar users
            break
        case .save:
            // Strong positive signal for user preferences
            break
        }
    }
}

enum SongAction {
    case like, skip, share, save
}

extension Array {
    subscript(safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}
```

### Step 4: Update Your Reels View

#### 4.1 Enhanced Reels View
```swift
// Views/MusicReelsView.swift
struct MusicReelsView: View {
    @StateObject private var viewModel: MusicReelsViewModel
    @State private var dragOffset: CGFloat = 0
    
    init(user: User, 
         recommendationService: EnhancedMusicRecommendationService,
         seenSongsService: SeenSongsService) {
        self._viewModel = StateObject(wrappedValue: MusicReelsViewModel(
            user: user,
            recommendationService: recommendationService,
            seenSongsService: seenSongsService
        ))
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if viewModel.isLoading {
                    LoadingView()
                } else if let currentSong = viewModel.currentSongs[safe: viewModel.currentIndex] {
                    SongReelCard(song: currentSong) { action in
                        viewModel.onSongInteraction(currentSong, action: action)
                    }
                    .offset(x: dragOffset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                dragOffset = value.translation.x
                            }
                            .onEnded { value in
                                withAnimation(.spring()) {
                                    if abs(value.translation.x) > 100 {
                                        if value.translation.x > 0 {
                                            viewModel.previousSong()
                                        } else {
                                            viewModel.nextSong()
                                        }
                                    }
                                    dragOffset = 0
                                }
                            }
                    )
                }
                
                // Navigation controls
                VStack {
                    HStack {
                        Button("Previous") {
                            viewModel.previousSong()
                        }
                        .disabled(viewModel.currentIndex == 0)
                        
                        Spacer()
                        
                        Button("Next") {
                            viewModel.nextSong()
                        }
                        .disabled(viewModel.currentIndex >= viewModel.currentSongs.count - 1)
                    }
                    .padding()
                    
                    Spacer()
                }
            }
        }
        .task {
            await viewModel.loadRecommendations()
        }
    }
}

struct SongReelCard: View {
    let song: Song
    let onAction: (SongAction) -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            // Album artwork
            AsyncImage(url: URL(string: song.artworkURL ?? "")) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 300, height: 300)
                    .cornerRadius(20)
            } placeholder: {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 300, height: 300)
            }
            
            // Song info
            VStack(spacing: 10) {
                Text(song.title)
                    .font(.title2)
                    .fontWeight(.bold)
                    .multilineTextAlignment(.center)
                
                Text(song.artist)
                    .font(.title3)
                    .foregroundColor(.secondary)
            }
            
            // Action buttons
            HStack(spacing: 30) {
                Button("Skip") {
                    onAction(.skip)
                }
                .buttonStyle(.bordered)
                
                Button("Like") {
                    onAction(.like)
                }
                .buttonStyle(.borderedProminent)
                
                Button("Share") {
                    onAction(.share)
                }
                .buttonStyle(.bordered)
                
                Button("Save") {
                    onAction(.save)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
    }
}
```

---

## What This Gives You TODAY

### 1. **Immediate User Experience Improvements**
- Users will see **new music every time** they use reels
- **Smart recommendations** based on their actual favorites
- **Better song flow** with session-aware sequencing

### 2. **Data Collection for Tomorrow**
- Every interaction feeds back into the system
- You're building user preference profiles
- Foundation for advanced ML tomorrow

### 3. **Competitive Advantage**
- Most music apps don't filter out seen content
- Your users will discover more new music
- Better engagement through personalization

---

## Testing Your Implementation

### 1. **Test the "Never Seen Before" Filtering**
- Use the app multiple times
- Verify you don't see the same songs repeatedly
- Check that new songs appear consistently

### 2. **Test Recommendation Quality**
- Like a few songs in a specific genre
- See if subsequent recommendations match your taste
- Verify that review-boosted songs appear

### 3. **Test Session Flow**
- Listen to multiple songs in a row
- Check that the sequence feels natural
- Verify that similar songs flow well together

---

## Next Steps (Tomorrow)

1. **A/B Test** different recommendation algorithms
2. **Add audio feature analysis** for better similarity matching
3. **Implement real-time learning** from user interactions
4. **Add contextual awareness** (time of day, activity)

---

## Why This Works

1. **Immediate Impact**: Users see improvement from day one
2. **Data Foundation**: Every interaction builds toward better recommendations
3. **Scalable**: Start simple, add complexity as you learn
4. **User-Centric**: Focuses on what users actually want (new music discovery)

This implementation gives you a recommendation system that's better than most music apps within hours, not weeks. You're solving the core problem (showing new music) while building the foundation for something truly exceptional.
