import SwiftUI
import UIKit
import Combine

// MARK: - Vertical Scroll Review Feed
struct SimpleReviewFeed: View {
    // MARK: - Configuration
    enum Filter {
        case all, songs, albums, artists
        case user(String)
        case userSongs(String), userAlbums(String), userArtists(String)
    }
    
    enum StartingItem {
        case song(Song), album(Album), artist(String)
    }
    
    // MARK: - Properties
    let filter: Filter
    let title: String?
    let onReviewTapped: ((UserFavorite, Profile?) -> Void)?
    let onUserTapped: ((Profile) -> Void)?
    let onReviewUpdated: (() -> Void)?
    let onAlbumArtTapped: ((UserFavorite) -> Void)?
    let startingItem: StartingItem?
    let initialTargetReviewId: String? // Direct review ID for deep linking
    
    // MARK: - State
    @StateObject private var reviewService = UnifiedReviewService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(\.presentationMode) private var presentationMode

    @State private var reviews: [UserFavorite] = []
    @State private var profiles: [String: Profile] = [:]
    @State private var isLoading = false
    @State private var hasMoreData = true
    @State private var currentPage = 0
    @State private var targetReviewId: String?
    @State private var shouldScrollToTarget = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var selectedArtistForDetail: String? = nil
    @GestureState private var dragOffset: CGSize = .zero
    
    // Enhanced deep linking state
    @State private var deepLinkReviewId: String?
    @State private var hasSearchedForDeepLink = false
    @State private var maxSearchPages = 5 // Limit search to prevent infinite loading
    @State private var scrollRetryCount = 0
    @State private var maxScrollRetries = 3
    
    private let pageSize = 20
    
    // MARK: - Initializer
    init(
        filter: Filter = .all,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        startingItem: StartingItem? = nil,
        targetReviewId: String? = nil
    ) {
        self.filter = filter
        self.title = title
        self.onReviewTapped = onReviewTapped
        self.onUserTapped = onUserTapped
        self.onReviewUpdated = onReviewUpdated
        self.onAlbumArtTapped = onAlbumArtTapped
        self.startingItem = startingItem
        self.initialTargetReviewId = targetReviewId
    }
    
    // MARK: - Body
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            if isLoading && reviews.isEmpty { loadingView }
            else if reviews.isEmpty { emptyView }
            else { pagedVerticalFeed }
        }
        .ignoresSafeArea() // <-- This is critical!
        .background(
            ZStack {
                NavigationLink(
                    destination: Group {
                        if let song = selectedSongForDetail {
                            NewSongDetailView(song: song)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedSongForDetail != nil },
                        set: { if !$0 { selectedSongForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
                
                NavigationLink(
                    destination: Group {
                        if let album = selectedAlbumForDetail {
                            AlbumDetailView(album: album)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedAlbumForDetail != nil },
                        set: { if !$0 { selectedAlbumForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
                
                NavigationLink(
                    destination: Group {
                        if let artist = selectedArtistForDetail {
                            ArtistDetailView(artistName: artist)
                                .environmentObject(authViewModel)
                        } else {
                            EmptyView()
                        }
                    },
                    isActive: Binding(
                        get: { selectedArtistForDetail != nil },
                        set: { if !$0 { selectedArtistForDetail = nil } }
                    )
                ) {
                    EmptyView()
                }
            }
            .hidden()
        )
        .gesture(dismissGesture)
        .onAppear {
            loadInitialReviews()
        }
    }

    private var dismissGesture: some Gesture {
            DragGesture()
            .updating($dragOffset) { value, state, _ in state = value.translation }
                .onEnded { value in
                if abs(value.translation.width) > 80 && abs(value.translation.width) > abs(value.translation.height) {
                        presentationMode.wrappedValue.dismiss()
                    }
            }
    }
    
    // MARK: - Loading & Empty Views
    private var loadingView: some View {
        VStack(spacing: 24) {
            ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white)).scaleEffect(1.5)
            VStack(spacing: 8) {
                Text("Loading Reviews").appTextStyle(.headline).foregroundColor(.white)
                Text("Finding the best music recommendations").appTextStyle(.secondary).foregroundColor(.gray).multilineTextAlignment(.center)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var emptyView: some View {
        VStack(spacing: 24) {
            Image(systemName: "music.note.list").appTextStyle(.display).foregroundColor(.gray)
            VStack(spacing: 12) {
                Text("No Reviews Yet").font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                Text("Be the first to share your thoughts!").appTextStyle(.body).foregroundColor(.gray).multilineTextAlignment(.center).padding(.horizontal, 32)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }
    
    // MARK: - Paged Vertical Feed
    @ViewBuilder
    private var pagedVerticalFeed: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(reviews) { review in
                            VerticalReviewCard(
                                review: review,
                                profile: profiles[review.userId],
                                isCurrentUser: review.userId == AuthService.shared.session?.user.id.uuidString,
                                onCardTapped: { onReviewTapped?(review, profiles[review.userId]) },
                                onReviewUpdated: onReviewUpdated,
                                onAlbumArtTapped: { favorite in
                                    if let onAlbumArtTapped = onAlbumArtTapped {
                                        onAlbumArtTapped(favorite)
                                    } else {
                                        switch favorite.itemType {
                                        case "song":
                                            if let song = favorite.toSong() {
                                                self.selectedSongForDetail = song
                                            }
                                        case "album":
                                            if let album = favorite.toAlbum() {
                                                self.selectedAlbumForDetail = album
                                            }
                                        case "artist":
                                            if let artistName = favorite.title {
                                                self.selectedArtistForDetail = artistName
                                            }
                                        default:
                                            break
                                        }
                                    }
                                },
                                enableShowMore: true
                            )
                            .frame(height: geometry.size.height)
                            .id(review.id.uuidString)
                            .onAppear { 
                                if review.id == reviews.last?.id { 
                                    Task {
                                        loadMoreReviews()
                                    }
                                } 
                            }
                        }
                    }
                }
                .onAppear {
                    if let targetId = targetReviewId {
                        print("🎯 [SimpleReviewFeed] Attempting to scroll to target review: \(targetId)")
                        // Add a small delay to ensure the view is fully loaded
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            proxy.scrollTo(targetId, anchor: .top)
                        }
                        shouldScrollToTarget = false
                    }
                }
                .onChange(of: shouldScrollToTarget) { scroll in
                    if scroll, let targetId = targetReviewId {
                        print("🎯 [SimpleReviewFeed] Scrolling to target review: \(targetId) (attempt \(scrollRetryCount + 1))")
                        // Add a small delay to ensure the view is fully loaded
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            proxy.scrollTo(targetId, anchor: .top)
                        }
                        shouldScrollToTarget = false
                        scrollRetryCount += 1
                        
                        // If we've tried multiple times and still haven't found it, try loading more content
                        if scrollRetryCount >= maxScrollRetries && !hasSearchedForDeepLink {
                            print("🔄 [SimpleReviewFeed] Scroll retries exhausted, attempting to load more content")
                            Task {
                                loadMoreReviews()
                            }
                        }
                    }
                }
            }
            .scrollTargetBehavior(.paging)
        }
    }

    // MARK: - Data Logic
    private func loadInitialReviews() {
        guard reviews.isEmpty else { return }
        
        // Set up deep linking target
        if let targetId = initialTargetReviewId {
            deepLinkReviewId = targetId
            print("🎯 [SimpleReviewFeed] Deep linking to review ID: \(targetId)")
        }
        
        loadReviews(isInitial: true)
    }

    private func loadMoreReviews() {
        guard !isLoading, hasMoreData else { return }
        
        // If we're searching for a deep link target and haven't found it yet, load more aggressively
        if let targetId = deepLinkReviewId, targetReviewId == nil, !hasSearchedForDeepLink {
            print("🔍 [SimpleReviewFeed] Loading more reviews to find deep link target: \(targetId)")
        }
        
        loadReviews()
    }

    private func loadReviews(isInitial: Bool = false) {
        isLoading = true
        let pageToLoad = isInitial ? 0 : currentPage + 1
        
        Task {
            do {
                let newReviews = try await fetchReviews(page: pageToLoad)
                let newProfiles = await loadProfiles(for: newReviews)
                
                await MainActor.run {
                    if isInitial {
                        reviews = newReviews
                        
                        // Handle deep linking with priority for targetReviewId
                        if let targetId = deepLinkReviewId {
                            if let index = newReviews.firstIndex(where: { $0.id.uuidString == targetId }) {
                                print("🎯 [SimpleReviewFeed] Found target review at index \(index)")
                                targetReviewId = newReviews[index].id.uuidString
                                shouldScrollToTarget = true
                                scrollRetryCount = 0 // Reset retry count when found
                            } else {
                                print("🎯 [SimpleReviewFeed] Target review not found in initial batch, will search more pages")
                                // Continue searching in subsequent pages
                            }
                        } else if let item = startingItem {
                            // Fallback to starting item matching
                            if let index = findIndexFor(item, in: newReviews) {
                                targetReviewId = newReviews[index].id.uuidString
                                shouldScrollToTarget = true
                                scrollRetryCount = 0 // Reset retry count when found
                            }
                        }
                    } else {
                        reviews.append(contentsOf: newReviews)
                        
                        // Continue searching for deep link target in subsequent pages
                        if let targetId = deepLinkReviewId, targetReviewId == nil, !hasSearchedForDeepLink {
                            if let index = reviews.firstIndex(where: { $0.id.uuidString == targetId }) {
                                print("🎯 [SimpleReviewFeed] Found target review in page \(pageToLoad) at index \(index)")
                                targetReviewId = reviews[index].id.uuidString
                                shouldScrollToTarget = true
                                hasSearchedForDeepLink = true
                                scrollRetryCount = 0 // Reset retry count when found
                            } else if pageToLoad >= maxSearchPages {
                                print("🎯 [SimpleReviewFeed] Reached max search pages, stopping deep link search")
                                hasSearchedForDeepLink = true
                                // Fallback: try to fetch the specific review directly
                                // Note: This will be called outside of MainActor.run
                                Task {
                                    await fetchSpecificReview(targetId: targetId)
                                }
                            }
                        }
                    }
                    
                    profiles.merge(newProfiles) { _, new in new }
                    hasMoreData = newReviews.count >= pageSize
                    if !isInitial {
                        currentPage = pageToLoad
                    }
                    isLoading = false
                }
            } catch {
                await MainActor.run { isLoading = false }
            }
        }
    }
    
    private func fetchReviews(page: Int) async throws -> [UserFavorite] {
        // Load more reviews initially when deep linking to increase chances of finding target
        let limit = (page == 0 && (startingItem != nil || initialTargetReviewId != nil)) ? pageSize * 15 : pageSize
        let offset = page * pageSize
        
        print("📄 [SimpleReviewFeed] Fetching page \(page) with limit \(limit), offset \(offset)")
        
        switch filter {
        case .all:
            return try await reviewService.fetchAllReviews(limit: limit, offset: offset)
        case .songs:
            let all = try await reviewService.fetchAllReviews(limit: limit * 2, offset: offset)
            return all.filter { $0.itemType == "song" }
        case .albums:
            let all = try await reviewService.fetchAllReviews(limit: limit * 2, offset: offset)
            return all.filter { $0.itemType == "album" }
        case .artists:
            let all = try await reviewService.fetchAllReviews(limit: limit * 2, offset: offset)
            return all.filter { $0.itemType == "artist" }
        case .user(let userId):
            return try await reviewService.fetchUserReviewsExcludingDiscoveries(userId: userId, limit: limit, offset: offset)
        case .userSongs(let userId):
            let all = try await reviewService.fetchUserReviewsExcludingDiscoveries(userId: userId, limit: limit * 2, offset: offset)
            return all.filter { $0.itemType == "song" }
        case .userAlbums(let userId):
            let all = try await reviewService.fetchUserReviewsExcludingDiscoveries(userId: userId, limit: limit * 2, offset: offset)
            return all.filter { $0.itemType == "album" }
        case .userArtists(let userId):
            let all = try await reviewService.fetchUserReviewsExcludingDiscoveries(userId: userId, limit: limit * 2, offset: offset)
            return all.filter { $0.itemType == "artist" }
        }
    }
    
    private func loadProfiles(for reviews: [UserFavorite]) async -> [String: Profile] {
        var profiles: [String: Profile] = [:]
        for review in reviews where review.user != nil {
            profiles[review.userId] = review.user!
        }
        return profiles
    }

    private func findIndexFor(_ startingItem: StartingItem, in reviews: [UserFavorite]) -> Int? {
        switch startingItem {
        case .song(let song):
            if let index = reviews.firstIndex(where: { $0.itemId == song.id.uuidString && $0.itemType == "song" }) { return index }
            return reviews.firstIndex { $0.matches(song: song) }
        case .album(let album):
            if let index = reviews.firstIndex(where: { $0.itemId == album.id.uuidString && $0.itemType == "album" }) { return index }
            return reviews.firstIndex { $0.matches(album: album) }
        case .artist(let artist):
            return reviews.firstIndex { $0.matches(artist: artist) }
        }
    }

    private func fetchSpecificReview(targetId: String) async {
        print("🔍 [SimpleReviewFeed] Attempting to fetch specific review with ID: \(targetId) after max search pages reached.")
        do {
            guard let targetUUID = UUID(uuidString: targetId) else {
                print("❌ [SimpleReviewFeed] Invalid UUID format for targetId: \(targetId)")
                return
            }
            if let specificReview = try await reviewService.fetchReviewById(targetUUID) {
                await MainActor.run {
                    if let index = reviews.firstIndex(where: { $0.id.uuidString == targetId }) {
                        reviews[index] = specificReview
                        print("✅ [SimpleReviewFeed] Found specific review at index \(index) and updated feed.")
                    } else {
                        print("✅ [SimpleReviewFeed] Adding specific review to the beginning of the feed.")
                        // Add it to the beginning so it's visible
                        reviews.insert(specificReview, at: 0)
                    }
                    targetReviewId = targetId
                    shouldScrollToTarget = true
                    scrollRetryCount = 0 // Reset retry count when found
                    print("✅ [SimpleReviewFeed] Deep linking target review found after fallback.")
                }
            } else {
                print("❌ [SimpleReviewFeed] Specific review not found in database.")
            }
        } catch {
            print("❌ [SimpleReviewFeed] Failed to fetch specific review with ID \(targetId): \(error.localizedDescription)")
        }
    }
}

// MARK: - Previews & Initializers
extension SimpleReviewFeed {
    static func allReviews(
        title: String = "All Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .all,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func songReviews(
        title: String = "Song Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .songs,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func songReviews(
        startingWith song: Song,
        title: String = "Song Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .songs,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .song(song),
            targetReviewId: targetReviewId
        )
    }
    
    static func albumReviews(
        title: String = "Album Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .albums,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func albumReviews(
        startingWith album: Album,
        title: String = "Album Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .albums,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .album(album),
            targetReviewId: targetReviewId
        )
    }
    
    static func artistReviews(
        title: String = "Artist Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .artists,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func artistReviews(
        startingWith artist: String,
        title: String = "Artist Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .artists,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .artist(artist),
            targetReviewId: targetReviewId
        )
    }
    
    static func userReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .user(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func userSongReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userSongs(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func userSongReviews(
        userId: String,
        startingWith song: Song,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userSongs(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .song(song),
            targetReviewId: targetReviewId
        )
    }
    
    static func userAlbumReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userAlbums(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func userAlbumReviews(
        userId: String,
        startingWith album: Album,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userAlbums(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .album(album),
            targetReviewId: targetReviewId
        )
    }
    
    static func userArtistReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userArtists(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            targetReviewId: targetReviewId
        )
    }
    
    static func userArtistReviews(
        userId: String,
        startingWith artist: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        targetReviewId: String? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userArtists(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .artist(artist),
            targetReviewId: targetReviewId
        )
    }
}

// MARK: - Preview
struct SimpleReviewFeed_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            SimpleReviewFeed.allReviews()
        }
    }
} 

// MARK: - Model Matching Helpers
extension UserFavorite {
    func matches(song: Song) -> Bool {
        guard itemType == "song" else { return false }
        if itemId == song.id.uuidString { return true }
        return title?.trimmed.lowercased() == song.title.trimmed.lowercased() && artist?.trimmed.lowercased() == song.artist.trimmed.lowercased()
    }
    
    func matches(album: Album) -> Bool {
        guard itemType == "album" else { return false }
        if itemId == album.id.uuidString { return true }
        return title?.trimmed.lowercased() == album.title.trimmed.lowercased() && artist?.trimmed.lowercased() == album.artist.trimmed.lowercased()
    }
    
    func matches(artist name: String) -> Bool {
        guard itemType == "artist" else { return false }
        return title?.trimmed.lowercased() == name.trimmed.lowercased()
    }
}

private extension String {
    var trimmed: String { self.trimmingCharacters(in: .whitespacesAndNewlines) }
} 


 
