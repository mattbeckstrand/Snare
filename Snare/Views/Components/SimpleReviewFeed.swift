import SwiftUI// If needed, or just ensure it's available

// MARK: - Vertical Scroll Review Feed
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
    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var currentIndex: Int
    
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
                pagedVerticalFeed
            }
            
            // Back chevron button
            Button(action: {
                presentationMode.wrappedValue.dismiss()
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.black)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.9))
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            }
            .padding(.top, max(UIApplication.shared.windows.first?.safeAreaInsets.top ?? 0, 16) + 8)
            .padding(.trailing, 20)
            .frame(maxWidth: .infinity, alignment: .trailing)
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
    
    // MARK: - Paged Vertical Feed (TikTok/Reels style, improved)
    // MARK: - Paged Vertical Feed (TikTok/Reels style, *true* vertical paging)

    @ViewBuilder
    private var pagedVerticalFeed: some View {
        GeometryReader { geometry in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(reviews.enumerated()), id: \.element.id) { index, review in
                        let profile = profiles[review.userId]
                        VerticalReviewCard(
                            review: review,
                            profile: profile,
                            isCurrentUser: review.userId == authViewModel.user?.id,
                            onCardTapped: { onReviewTapped?(review, profile) }
                        )
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .onAppear {
                            if index == reviews.count - 1 && hasMoreData {
                                loadMoreReviews()
                            }
                        }
                    }
                }
            }
            .scrollTargetBehavior(.paging)
            .frame(width: geometry.size.width, height: geometry.size.height)
            .ignoresSafeArea()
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

// MARK: - Vertical Review Card
struct VerticalReviewCard: View {
    let review: UserFavorite
    let profile: Profile?
    let isCurrentUser: Bool
    let onCardTapped: () -> Void
    @State private var imageLoaded = false
    
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // Header with user info and timestamp
                headerSection
                    .padding(.horizontal, 24)
                    .padding(.top, 60)
                    .padding(.bottom, 20)
                
                // Main content area
                VStack(spacing: 24) {
                    // Album artwork section
                    albumArtworkSection
                        .padding(.horizontal, 24)
                    
                    // Title and artist section
                    titleArtistSection
                        .padding(.horizontal, 24)
                    
                    // Rating section
                    if let rating = review.rating, rating > 0 {
                        ratingSection(rating: rating)
                            .padding(.horizontal, 24)
                    }
                    
                    // Review text section
                    if let reviewText = review.review, !reviewText.isEmpty {
                        reviewTextSection(reviewText: reviewText)
                            .padding(.horizontal, 24)
                    }
                    
                    Spacer()
                }
                
                // Bottom spacing
                Spacer()
                    .frame(height: 40)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(Color.white)
            .onTapGesture {
                onCardTapped()
            }
        }
    }
    
    // MARK: - Header Section
    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(reviewLabel)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.black)
                
                Text(formatDate(review.createdAt))
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.gray.opacity(0.8))
            }
            
            Spacer()
            
            // Item type indicator
            itemTypeIndicator
        }
    }
    
    private var itemTypeIndicator: some View {
        HStack(spacing: 6) {
            Image(systemName: getItemTypeIcon())
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white)
            
            Text(getItemTypeText().uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(getItemTypeColor())
        .clipShape(Capsule())
    }
    
    // MARK: - Album Artwork Section
    private var albumArtworkSection: some View {
        VStack(spacing: 16) {
            albumArtworkView
                .frame(width: 280, height: 280)
                .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 8)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.gray.opacity(0.1), lineWidth: 1)
                )
        }
    }
    
    private var albumArtworkView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24)
                .fill(Color.gray.opacity(0.08))
            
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
                .clipShape(RoundedRectangle(cornerRadius: 24))
            } else {
                placeholderView
            }
        }
    }
    
    private var placeholderView: some View {
        VStack(spacing: 16) {
            Image(systemName: getPlaceholderIcon())
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.gray.opacity(0.4))
            
            Text(getPlaceholderText())
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.gray.opacity(0.6))
        }
    }
    
    // MARK: - Title and Artist Section
    private var titleArtistSection: some View {
        VStack(spacing: 8) {
            Text(review.title ?? "Unknown")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.black)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            
            if let artist = review.artist, !artist.isEmpty {
                Text(artist)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.gray.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
            }
        }
    }
    
    // MARK: - Rating Section
    private func ratingSection(rating: Int) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { star in
                    Image(systemName: star <= rating ? "star.fill" : "star")
                        .font(.system(size: 20))
                        .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                }
            }
            
            Text("\(rating)/5")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.gray.opacity(0.7))
        }
    }
    
    // MARK: - Review Text Section
    private func reviewTextSection(reviewText: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.black)
            
            Text(reviewText)
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(.black.opacity(0.8))
                .multilineTextAlignment(.leading)
                .lineLimit(8)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.gray.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
    
    // MARK: - Helper Methods
    private var reviewLabel: String {
        if isCurrentUser {
            return "Your Review"
        } else {
            let name = profile?.displayName ?? profile?.username ?? "User"
            return "\(name)'s Review"
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }
    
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
    
    private func getItemTypeIcon() -> String {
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
    
    private func getItemTypeText() -> String {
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
    
    private func getItemTypeColor() -> Color {
        switch review.itemType {
        case "song":
            return Color.blue
        case "album":
            return Color.purple
        case "artist":
            return Color.orange
        default:
            return Color.gray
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
