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
    
    private let pageSize = 20
    
    // MARK: - Initializer
    init(
        filter: Filter = .all,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil,
        startingItem: StartingItem? = nil
    ) {
        self.filter = filter
        self.title = title
        self.onReviewTapped = onReviewTapped
        self.onUserTapped = onUserTapped
        self.onReviewUpdated = onReviewUpdated
        self.onAlbumArtTapped = onAlbumArtTapped
        self.startingItem = startingItem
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
        .onAppear(perform: loadInitialReviews)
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
                Text("Loading Reviews").font(.system(size: 20, weight: .semibold)).foregroundColor(.white)
                Text("Finding the best music recommendations").font(.system(size: 15, weight: .regular)).foregroundColor(.gray).multilineTextAlignment(.center)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var emptyView: some View {
        VStack(spacing: 24) {
            Image(systemName: "music.note.list").font(.system(size: 48, weight: .light)).foregroundColor(.gray)
            VStack(spacing: 12) {
                Text("No Reviews Yet").font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                Text("Be the first to share your thoughts!").font(.system(size: 16, weight: .regular)).foregroundColor(.gray).multilineTextAlignment(.center).padding(.horizontal, 32)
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
                                isCurrentUser: review.userId == authViewModel.user?.id,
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
                            .id(review.id)
                            .onAppear { if review.id == reviews.last?.id { loadMoreReviews() } }
                        }
                    }
                }
                .onAppear {
                    if let targetId = targetReviewId {
                        print("DEBUG: Initial onAppear scroll to targetReviewId: \(targetId)")
                        proxy.scrollTo(targetId, anchor: .top)
                        shouldScrollToTarget = false
                    }
                }
                .onChange(of: shouldScrollToTarget) { scroll in
                    if scroll, let targetId = targetReviewId {
                        print("DEBUG: Scrolling to targetReviewId: \(targetId)")
                        proxy.scrollTo(targetId, anchor: .top)
                        shouldScrollToTarget = false
                    }
                }
            }
            .scrollTargetBehavior(.paging)
        }
    }

    // MARK: - Data Logic
    private func loadInitialReviews() {
        guard reviews.isEmpty else { return }
        loadReviews(isInitial: true)
    }

    private func loadMoreReviews() {
        guard !isLoading, hasMoreData else { return }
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
                        if let item = startingItem {
                            if let index = findIndexFor(item, in: newReviews) {
                                targetReviewId = newReviews[index].id
                                shouldScrollToTarget = true
                                print("DEBUG: Found starting item at index \(index). targetReviewId set to \(targetReviewId ?? "nil")")
                            } else {
                                print("DEBUG: Starting item NOT found in first batch of reviews (count: \(newReviews.count)). Will start at top.")
                            }
                        }
                        } else {
                        reviews.append(contentsOf: newReviews)
                    }
                    profiles.merge(newProfiles) { _, new in new }
                    hasMoreData = newReviews.count >= pageSize
                    if !isInitial {
                        currentPage = pageToLoad
                        // If we haven't located the starting item yet, attempt to find it in the newly loaded page
                        if targetReviewId == nil, let item = startingItem, let index = findIndexFor(item, in: reviews) {
                            targetReviewId = reviews[index].id
                            shouldScrollToTarget = true
                            print("DEBUG: Found starting item in subsequent page at index \(index). targetReviewId now set to \(targetReviewId ?? "nil")")
                        }
                    }
                    isLoading = false
                }
            } catch {
                await MainActor.run { isLoading = false }
            }
        }
    }
    
    private func fetchReviews(page: Int) async throws -> [UserFavorite] {
        let limit = (page == 0 && startingItem != nil) ? pageSize * 15 : pageSize
        let offset = page * pageSize
        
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
}

// MARK: - Previews & Initializers
extension SimpleReviewFeed {
    static func allReviews(
        title: String = "All Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .all,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func songReviews(
        title: String = "Song Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .songs,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func songReviews(
        startingWith song: Song,
        title: String = "Song Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .songs,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .song(song)
        )
    }
    
    static func albumReviews(
        title: String = "Album Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .albums,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func albumReviews(
        startingWith album: Album,
        title: String = "Album Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .albums,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .album(album)
        )
    }
    
    static func artistReviews(
        title: String = "Artist Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .artists,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func artistReviews(
        startingWith artist: String,
        title: String = "Artist Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .artists,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .artist(artist)
        )
    }
    
    static func userReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .user(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func userSongReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userSongs(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func userSongReviews(
        userId: String,
        startingWith song: Song,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userSongs(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .song(song)
        )
    }
    
    static func userAlbumReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userAlbums(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func userAlbumReviews(
        userId: String,
        startingWith album: Album,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userAlbums(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .album(album)
        )
    }
    
    static func userArtistReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userArtists(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    static func userArtistReviews(
        userId: String,
        startingWith artist: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userArtists(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onAlbumArtTapped: onAlbumArtTapped,
            startingItem: .artist(artist)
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


 
