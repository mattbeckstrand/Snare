import SwiftUI

struct AlbumDetailView: View {
    let album: Album
    let isOwner: Bool
    var reviewNavigationData: ReviewNavigationData? = nil
    var onNavigateToAlbum: ((Album) -> Void)? = nil
    var onDelete: () -> Void
    var onDone: (() -> Void)? = nil
    var onUpdate: (() -> Void)? = nil
    @State private var showMenu = false
    @State private var showDeleteAlert = false
    @State private var rating: Int = 0
    @State private var review: String = ""
    @State private var originalReview: String = "" // Track original review to detect changes

    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    @State private var isLoadingReview = false
    @State private var saveTask: Task<Void, Never>?
    @State private var hasLoadedInitialData = false
    @State private var isFavorite = false
    @State private var isAddingToFavorites = false

    var body: some View {
        VStack(spacing: 16) {
            if !album.artworkUrl.isEmpty {
                CachedAsyncImage(urlString: album.artworkUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fit)
                } placeholder: {
                    Color(.systemGray5)
                }
                .frame(width: 180, height: 180)
                .cornerRadius(16)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemGray5))
                    .frame(width: 180, height: 180)
                    .overlay(
                        Image(systemName: "opticaldisc")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                    )
            }
            Text(album.title)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(album.artist)
                .font(.headline).foregroundColor(.secondary)
            

            
            // Star Rating
            VStack(spacing: 8) {
                Text("Your Rating")
                    .font(.headline)
                StarRatingView(
                    rating: $rating,
                    onRatingChanged: { newRating in
                        print("[DEBUG] AlbumDetailView: Rating changed to \(newRating) for album \(album.title)")
                        Task {
                            // If not already a favorite, add it first
                            if !isFavorite {
                                await addToFavoritesAsync()
                            }
                            await profileViewModel.updateAlbumRating(album, rating: newRating)
                            print("[DEBUG] AlbumDetailView: Successfully updated rating in database")
                            // Notify parent to refresh
                            await MainActor.run {
                                onUpdate?()
                            }
                        }
                    },
                    size: 24
                )
            }
            // --- Expanding review field ---
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Review")
                    .font(.headline)
                if isLoadingReview {
                    ProgressView()
                        .frame(minHeight: 40, maxHeight: 160)
                } else {
                    ZStack(alignment: .topLeading) {
                        if review.isEmpty {
                            Text("Leave a review")
                                .foregroundColor(.gray)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 8)
                        }
                        TextEditor(text: $review)
                            .frame(minHeight: 40, maxHeight: 160)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .onChange(of: review) { newValue in
                                // Only save if we've loaded initial data and the review actually changed
                                guard hasLoadedInitialData && newValue != originalReview else { return }
                                
                                // Cancel previous save task
                                saveTask?.cancel()
                                
                                // Create new debounced save task
                                saveTask = Task {
                                    try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second delay
                                    if !Task.isCancelled {
                                        // If not already a favorite, add it first
                                        if !isFavorite {
                                            await addToFavoritesAsync()
                                        }
                                        await profileViewModel.updateAlbumReview(album, review: newValue)
                                        await MainActor.run {
                                            originalReview = newValue // Update original after successful save
                                            // Notify parent to refresh
                                            onUpdate?()
                                        }
                                    }
                                }
                            }
                    }
                }
            }.padding(.horizontal)
            Spacer()
        }
        .gesture(
            DragGesture()
                .onEnded { value in
                    guard let navData = reviewNavigationData else { return }
                    
                    let threshold: CGFloat = 50
                    let verticalMovement = value.translation.height
                    
                    if verticalMovement < -threshold && navData.hasNext {
                        // Swipe up - go to next review
                        if let nextAlbum = navData.nextItem as? Album {
                            onNavigateToAlbum?(nextAlbum)
                        }
                    } else if verticalMovement > threshold && navData.hasPrevious {
                        // Swipe down - go to previous review
                        if let previousAlbum = navData.previousItem as? Album {
                            onNavigateToAlbum?(previousAlbum)
                        }
                    }
                }
        )
        .padding(.top)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                if let navData = reviewNavigationData {
                    // Just show the counter, no buttons
                    Text("\(navData.currentIndex + 1)/\(navData.totalCount)")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
            }
            
            ToolbarItem(placement: .navigationBarTrailing) {
                if isOwner {
                    Menu {
                        Button(role: .destructive) {
                            showDeleteAlert = true
                        } label: {
                            Label("Delete Favorite", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title2)
                    }
                } else {
                    Button("Done") {
                        onDone?()
                    }
                    .font(.headline)
                }
            }
        }
        .alert(isPresented: $showDeleteAlert) {
            Alert(
                title: Text("Delete Favorite"),
                message: Text("Are you sure you want to remove this album from your favorites?"),
                primaryButton: .destructive(Text("Delete"), action: onDelete),
                secondaryButton: .cancel()
            )
        }
        .onAppear {
            loadReviewAndRating()
        }
        .onDisappear {
            // Cancel any pending save tasks
            saveTask?.cancel()
            
            // Only save if the review actually changed from the original
            if hasLoadedInitialData && review != originalReview {
                Task {
                    await profileViewModel.updateAlbumReview(album, review: review)
                    // Notify parent to refresh
                    await MainActor.run {
                        onUpdate?()
                    }
                }
            }
        }
    }
    
    private func loadReviewAndRating() {
        // Reset state for new album
        hasLoadedInitialData = false
        isLoadingReview = true
        
        Task {
            // Check if album is already a favorite
            let isAlreadyFavorite = profileViewModel.favoriteAlbums.contains { $0.id == album.id }
            
            // Load both review and rating concurrently
            async let reviewTask = profileViewModel.getAlbumReview(album)
            async let ratingTask = profileViewModel.getAlbumRating(album)
            
            let savedReview = await reviewTask ?? ""
            let savedRating = await ratingTask ?? 0
            
            await MainActor.run {
                isFavorite = isAlreadyFavorite
                review = savedReview
                originalReview = savedReview // Set original to compare against changes
                rating = savedRating
                isLoadingReview = false
                hasLoadedInitialData = true // Mark as loaded
            }
        }
    }
    
    private func addToFavorites() {
        Task {
            await addToFavoritesAsync()
        }
    }
    
    private func addToFavoritesAsync() async {
        await MainActor.run {
            isAddingToFavorites = true
        }
        
        await profileViewModel.addFavoriteAlbum(album)
        await profileViewModel.fetchFavorites() // Refresh the favorites list
        
        await MainActor.run {
            isFavorite = true
            isAddingToFavorites = false
        }
    }
} 