import SwiftUI

// MARK: - TikTok-Style Review Feed
struct SimpleReviewFeed: View {
    // MARK: - Configuration
    enum Filter {
        case all
        case songs
        case albums
        case artists
        case user(String)
        case userSongs(String)
        case userAlbums(String)
        case userArtists(String)
    }
    
    // MARK: - Properties
    let filter: Filter
    let title: String?
    let onReviewTapped: ((UserFavorite, Profile?) -> Void)?
    let onUserTapped: ((Profile) -> Void)?
    let initialIndex: Int?
    
    // MARK: - State
    @StateObject private var reviewService = UnifiedReviewService.shared
    @State private var reviews: [UserFavorite] = []
    @State private var profiles: [String: Profile] = [:]
    @State private var isLoading = false
    @State private var hasMoreData = true
    @State private var currentPage = 0
    @State private var currentIndex: Int
    @Environment(\.presentationMode) private var presentationMode
    
    private let pageSize = 20
    
    // MARK: - Initializers
    init(
        filter: Filter = .all,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        initialIndex: Int? = nil
    ) {
        self.filter = filter
        self.title = title
        self.onReviewTapped = onReviewTapped
        self.onUserTapped = onUserTapped
        self.initialIndex = initialIndex
        _currentIndex = State(initialValue: initialIndex ?? 0)
    }
    
    // MARK: - Body
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.white.ignoresSafeArea()
            
            if isLoading && reviews.isEmpty {
                loadingView
            } else if reviews.isEmpty {
                emptyView
            } else {
                tiktokStyleFeed
            }
            // Back chevron button
            Button(action: {
                presentationMode.wrappedValue.dismiss()
            }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.black)
                    .padding(12)
                    .background(Color.white.opacity(0.85))
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.08), radius: 2, x: 0, y: 1)
            }
            .padding(.top,  max(UIApplication.shared.windows.first?.safeAreaInsets.top ?? 0, 16) + 4)
            .padding(.leading, 16)
        }
        .onAppear {
            loadReviews()
        }
    }
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
                .tint(.black)
            
            Text("Loading reviews...")
                .font(.headline)
                .foregroundColor(.black)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Empty View
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "star.slash")
                .font(.system(size: 48))
                .foregroundColor(.gray)
            
            Text("No reviews yet")
                .font(.headline)
                .foregroundColor(.black)
            
            Text("Be the first to share your thoughts!")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    // MARK: - TikTok Style Feed
    private var tiktokStyleFeed: some View {
        GeometryReader { geometry in
            TabView(selection: $currentIndex) {
                ForEach(Array(reviews.enumerated()), id: \.element.id) { index, review in
                    let profile = profiles[review.userId]
                    TikTokReviewCard(
                        review: review,
                        profile: profile,
                        onUserTapped: {
                            if let profile = profile {
                                onUserTapped?(profile)
                            }
                        },
                        onCardTapped: {
                            onReviewTapped?(review, profile)
                        }
                    )
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .tag(index)
                    .onAppear {
                        if index == reviews.count - 1 && hasMoreData {
                            loadMoreReviews()
                        }
                    }
                }
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            .rotationEffect(.degrees(-90))
            .frame(width: geometry.size.width, height: geometry.size.height)
            .ignoresSafeArea()
            .onAppear {
                if let initialIndex = initialIndex {
                    currentIndex = initialIndex
                }
            }
            .rotationEffect(.degrees(90))
        }
    }
    
    // MARK: - Data Loading
    private func loadReviews() {
        guard !isLoading else { return }
        
        isLoading = true
        
        Task {
            do {
                let newReviews = try await fetchReviews(page: 0)
                let newProfiles = await loadProfiles(for: newReviews)
                
                await MainActor.run {
                    self.reviews = newReviews
                    self.profiles = newProfiles
                    self.currentPage = 0
                    self.hasMoreData = newReviews.count >= pageSize
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    // Handle error
                }
            }
        }
    }
    
    private func loadMoreReviews() {
        guard !isLoading && hasMoreData else { return }
        
        isLoading = true
        
        Task {
            do {
                let newReviews = try await fetchReviews(page: currentPage + 1)
                let newProfiles = await loadProfiles(for: newReviews)
                
                await MainActor.run {
                    self.reviews.append(contentsOf: newReviews)
                    self.profiles.merge(newProfiles) { _, new in new }
                    self.currentPage += 1
                    self.hasMoreData = newReviews.count >= pageSize
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    // Handle error
                }
            }
        }
    }
    
    // MARK: - Data Fetching
    private func fetchReviews(page: Int) async throws -> [UserFavorite] {
        let offset = page * pageSize
        
        switch filter {
        case .all:
            return try await reviewService.fetchAllReviews(limit: pageSize, offset: offset)
        case .songs:
            // Filter for songs only
            let allReviews = try await reviewService.fetchAllReviews(limit: pageSize * 2, offset: offset)
            return allReviews.filter { $0.itemType == "song" }
        case .albums:
            // Filter for albums only
            let allReviews = try await reviewService.fetchAllReviews(limit: pageSize * 2, offset: offset)
            return allReviews.filter { $0.itemType == "album" }
        case .artists:
            // Filter for artists only
            let allReviews = try await reviewService.fetchAllReviews(limit: pageSize * 2, offset: offset)
            return allReviews.filter { $0.itemType == "artist" }
        case .user(let userId):
            return try await reviewService.fetchUserReviews(userId: userId, limit: pageSize, offset: offset)
        case .userSongs(let userId):
            let userReviews = try await reviewService.fetchUserReviews(userId: userId, limit: pageSize * 2, offset: offset)
            return userReviews.filter { $0.itemType == "song" }
        case .userAlbums(let userId):
            let userReviews = try await reviewService.fetchUserReviews(userId: userId, limit: pageSize * 2, offset: offset)
            return userReviews.filter { $0.itemType == "album" }
        case .userArtists(let userId):
            let userReviews = try await reviewService.fetchUserReviews(userId: userId, limit: pageSize * 2, offset: offset)
            return userReviews.filter { $0.itemType == "artist" }
        }
    }
    
    private func loadProfiles(for reviews: [UserFavorite]) async -> [String: Profile] {
        var profiles: [String: Profile] = [:]
        
        for review in reviews {
            if let user = review.user {
                profiles[review.userId] = user
            }
        }
        
        return profiles
    }
}

// MARK: - TikTok Style Review Card
struct TikTokReviewCard: View {
    let review: UserFavorite
    let profile: Profile?
    let onUserTapped: () -> Void
    let onCardTapped: () -> Void
    
    @State private var imageLoaded = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color.white,
                        Color.gray.opacity(0.08),
                        Color.white
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                VStack(alignment: .center, spacing: 20) {
                    // Album artwork pinned to top
                    albumArtworkView
                        .frame(width: min(geometry.size.width * 0.85, 380), height: min(geometry.size.width * 0.85, 380))
                        .onTapGesture { onCardTapped() }
                        .shadow(color: .black.opacity(0.18), radius: 24, x: 0, y: 12)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .padding(.top, geometry.safeAreaInsets.top + 16)
                    // Song/Album/Artist info
                    mediaInfoView
                    // Star rating
                    if let rating = review.rating, rating > 0 {
                        starRatingView(rating: rating)
                    }
                    // Review text
                    if let reviewText = review.review, !reviewText.isEmpty {
                        reviewTextView(reviewText)
                    }
                    // User info
                    if let profile = profile {
                        userInfoView(profile: profile)
                    }
                    Spacer(minLength: geometry.safeAreaInsets.bottom + 16)
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                .padding(.horizontal, 0)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
    }
    
    // MARK: - Album Artwork View
    private var albumArtworkView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.gray.opacity(0.2))
                .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 5)
            
            if let metadata = review.itemMetadata,
               let data = metadata.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let artUrl = json["albumArtUrl"] as? String,
               !artUrl.isEmpty {
                CachedAsyncImage(urlString: artUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .onAppear {
                            imageLoaded = true
                        }
                } placeholder: {
                    placeholderView
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                placeholderView
            }
        }
    }
    
    private var placeholderView: some View {
        VStack(spacing: 12) {
            Image(systemName: getPlaceholderIcon())
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.gray.opacity(0.6))
            
            Text(getPlaceholderText())
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.gray.opacity(0.6))
        }
    }
    
    // MARK: - Media Info View
    private var mediaInfoView: some View {
        VStack(spacing: 8) {
            Text(review.title ?? "Unknown")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.black)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            
            if let artist = review.artist, !artist.isEmpty {
                Text(artist)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
            }
        }
    }
    
    // MARK: - Star Rating View
    private func starRatingView(rating: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: star <= rating ? "star.fill" : "star")
                    .font(.system(size: 24))
                    .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
            }
        }
    }
    
    // MARK: - Review Text View
    private func reviewTextView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 18, weight: .medium))
            .foregroundColor(.black)
            .multilineTextAlignment(.center)
            .lineLimit(6)
            .padding(.horizontal, 20)
    }
    
    // MARK: - User Info View
    private func userInfoView(profile: Profile) -> some View {
        Button(action: onUserTapped) {
            HStack(spacing: 12) {
                // User avatar
                if let avatarUrl = profile.avatar_url, !avatarUrl.isEmpty {
                    CachedAsyncImage(urlString: avatarUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Circle()
                            .fill(Color.gray.opacity(0.3))
                            .overlay(
                                Image(systemName: "person.fill")
                                    .foregroundColor(.white.opacity(0.6))
                            )
                    }
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                } else {
                    Circle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 40, height: 40)
                        .overlay(
                            Image(systemName: "person.fill")
                                .foregroundColor(.white.opacity(0.6))
                        )
                }
                
                // User name
                Text(profile.display_name ?? profile.username ?? "Unknown User")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.black)
                
                Spacer()
            }
            .padding(.horizontal, 20)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - Helper Methods
    private func getPlaceholderIcon() -> String {
        switch review.itemType {
        case "song":
            return "music.note"
        case "album":
            return "opticaldisc"
        case "artist":
            return "person.2.fill"
        default:
            return "music.note"
        }
    }
    
    private func getPlaceholderText() -> String {
        switch review.itemType {
        case "song":
            return "Song"
        case "album":
            return "Album"
        case "artist":
            return "Artist"
        default:
            return "Music"
        }
    }
}

// MARK: - Convenience Initializers
extension SimpleReviewFeed {
    static func allReviews(
        title: String = "All Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .all,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func songReviews(
        title: String = "Song Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .songs,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func albumReviews(
        title: String = "Album Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .albums,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func artistReviews(
        title: String = "Artist Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .artists,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func userReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .user(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func userSongReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        initialIndex: Int? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userSongs(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: initialIndex
        )
    }
    
    static func userAlbumReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        initialIndex: Int? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userAlbums(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: initialIndex
        )
    }
    
    static func userArtistReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        initialIndex: Int? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userArtists(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: initialIndex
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