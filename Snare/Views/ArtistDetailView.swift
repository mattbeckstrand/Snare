import SwiftUI

struct ArtistDetailView: View {
    let artist: String
    let isOwner: Bool
    var reviewNavigationData: ReviewNavigationData? = nil
    var onNavigateToArtist: ((String) -> Void)? = nil
    var onDelete: () -> Void
    var onDone: (() -> Void)? = nil
    var onUpdate: (() -> Void)? = nil
    @State private var showMenu = false
    @State private var showDeleteAlert = false
    @State private var note: String = ""
    @State private var originalNote: String = "" // Track original note to detect changes

    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    @State private var isLoadingReview = false
    @State private var saveTask: Task<Void, Never>?
    @State private var userRating: Int = 0
    @State private var hasLoadedInitialData = false
    @State private var isFavorite = false
    @State private var isAddingToFavorites = false

    var body: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemGray5))
                .frame(width: 180, height: 180)
                .overlay(
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                )
            Text(artist)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            

            
            // Star Rating
            VStack(spacing: 8) {
                Text("Your Rating")
                    .font(.headline)
                StarRatingView(
                    rating: $userRating,
                    onRatingChanged: { newRating in
                        print("[DEBUG] ArtistDetailView: Rating changed to \(newRating) for artist \(artist)")
                        Task {
                            // If not already a favorite, add it first
                            if !isFavorite {
                                await addToFavoritesAsync()
                            }
                            await profileViewModel.updateArtistRating(artist, rating: newRating)
                            print("[DEBUG] ArtistDetailView: Successfully updated rating in database")
                            // Notify parent to refresh
                            await MainActor.run {
                                onUpdate?()
                            }
                        }
                    },
                    size: 24
                )
            }
            
            // --- Expanding note field ---
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Note")
                    .font(.headline)
                if isLoadingReview {
                    ProgressView()
                        .frame(minHeight: 40, maxHeight: 160)
                } else {
                    ZStack(alignment: .topLeading) {
                        if note.isEmpty {
                            Text("Leave a review")
                                .foregroundColor(.gray)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 8)
                        }
                        TextEditor(text: $note)
                            .frame(minHeight: 40, maxHeight: 160)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .onChange(of: note) { newValue in
                                // Only save if we've loaded initial data and the note actually changed
                                guard hasLoadedInitialData && newValue != originalNote else { return }
                                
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
                                        await profileViewModel.updateArtistReview(artist, review: newValue)
                                        await MainActor.run {
                                            originalNote = newValue // Update original after successful save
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
                        if let nextArtist = navData.nextItem as? String {
                            onNavigateToArtist?(nextArtist)
                        }
                    } else if verticalMovement > threshold && navData.hasPrevious {
                        // Swipe down - go to previous review
                        if let previousArtist = navData.previousItem as? String {
                            onNavigateToArtist?(previousArtist)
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
                message: Text("Are you sure you want to remove this artist from your favorites?"),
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
            
            // Only save if the note actually changed from the original
            if hasLoadedInitialData && note != originalNote {
                Task {
                    await profileViewModel.updateArtistReview(artist, review: note)
                    // Notify parent to refresh
                    await MainActor.run {
                        onUpdate?()
                    }
                }
            }
        }
    }
    
    private func loadReviewAndRating() {
        // Reset state for new artist
        hasLoadedInitialData = false
        isLoadingReview = true
        
        Task {
            // Check if artist is already a favorite
            let isAlreadyFavorite = profileViewModel.favoriteArtists.contains { $0 == artist }
            
            // Load both review and rating concurrently
            async let reviewTask = profileViewModel.getArtistReview(artist)
            async let ratingTask = profileViewModel.getArtistRating(artist)
            
            let savedReview = await reviewTask ?? ""
            let savedRating = await ratingTask ?? 0
            
            await MainActor.run {
                isFavorite = isAlreadyFavorite
                note = savedReview
                originalNote = savedReview // Set original to compare against changes
                userRating = savedRating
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
        
        await profileViewModel.addFavoriteArtist(artist)
        await profileViewModel.fetchFavorites() // Refresh the favorites list
        
        await MainActor.run {
            isFavorite = true
            isAddingToFavorites = false
        }
    }
} 
