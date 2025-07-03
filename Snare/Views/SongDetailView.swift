import SwiftUI

struct SongDetailView: View {
    let song: Song
    let isOwner: Bool
    var reviewNavigationData: ReviewNavigationData? = nil
    var onNavigateToSong: ((Song) -> Void)? = nil
    var onDelete: () -> Void
    var onDone: (() -> Void)? = nil
    var onUpdate: (() -> Void)? = nil
    @State private var showMenu = false
    @State private var showDeleteAlert = false
    @State private var userNote: String = ""
    @State private var originalNote: String = "" // Track original note to detect changes

    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    @State private var isLoadingReview = false
    @State private var saveTask: Task<Void, Never>?
    @State private var userRating: Int = 0
    @State private var isLoadingRating = false
    @State private var hasLoadedInitialData = false
    @State private var isFavorite = false
    @State private var isAddingToFavorites = false
    @State private var showShareDiscoverySheet = false
    
    var body: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if !song.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: song.albumArtUrl) { image in
                            image.resizable().aspectRatio(contentMode: .fit)
                        } placeholder: {
                            Color(.systemGray5)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(.systemGray5))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray)
                            )
                    }
                }
                .frame(width: 250, height: 250)
                .cornerRadius(16)

                // Vertical icon stack (Reels style)
                VStack(spacing: 24) {
                    Button {
                        // Like action (reuse favorite logic)
                        isFavorite.toggle()
                        Task { await toggleFavorite() }
                    } label: {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 32))
                            .foregroundColor(isFavorite ? .red : .white)
                            .shadow(radius: 4)
                    }

                    Button {
                        // Show comments (toggle state)
                    } label: {
                        Image(systemName: "bubble.right")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .shadow(radius: 4)
                    }

                    Button {
                        // Share action (existing share sheet)
                        showShareDiscoverySheet = true
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .shadow(radius: 4)
                    }
                }
                .padding(16)
            }
            Text(song.title)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(song.artist)
                .font(.headline).foregroundColor(.secondary)
            Text(song.album)
                .font(.subheadline).foregroundColor(.gray)
            

            
            // Star Rating
            VStack(spacing: 8) {
                Text("Your Rating")
                    .font(.headline)
                if isLoadingRating {
                    ProgressView()
                } else {
                    StarRatingView(
                        rating: $userRating,
                        onRatingChanged: { newRating in
                            print("[DEBUG] SongDetailView: Rating changed to \(newRating) for song \(song.title)")
                            Task {
                                // If not already a favorite, add it first
                                if !isFavorite {
                                    await addToFavoritesAsync()
                                }
                                await profileViewModel.updateSongRating(song, rating: newRating)
                                print("[DEBUG] SongDetailView: Successfully updated rating in database")
                                // Notify parent to refresh
                                await MainActor.run {
                                    onUpdate?()
                                }
                            }
                        },
                        size: 24
                    )
                }
            }
            
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Note")
                    .font(.headline)
                if isLoadingReview {
                    ProgressView()
                        .frame(height: 60)
                } else {
                    ZStack(alignment: .topLeading) {
                        if userNote.isEmpty {
                            Text("Leave a review")
                                .foregroundColor(.gray)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 8)
                        }
                        TextEditor(text: $userNote)
                            .frame(height: 60)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .onChange(of: userNote) { newValue in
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
                                        await profileViewModel.updateSongReview(song, review: newValue)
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
            
            // Share Discovery Button
            Button(action: {
                showShareDiscoverySheet = true
            }) {
                HStack {
                    Image(systemName: "heart.circle.fill")
                        .font(.system(size: 16))
                    Text("Share Discovery")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color.blue)
                .cornerRadius(25)
            }
            .padding(.top, 8)
            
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
                        if let nextSong = navData.nextItem as? Song {
                            onNavigateToSong?(nextSong)
                        }
                    } else if verticalMovement > threshold && navData.hasPrevious {
                        // Swipe down - go to previous review
                        if let previousSong = navData.previousItem as? Song {
                            onNavigateToSong?(previousSong)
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
            
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button("Done") {
                    onDone?()
                }
                .font(.headline)
                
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
                }
            }
        }
        .alert(isPresented: $showDeleteAlert) {
            Alert(
                title: Text("Delete Favorite"),
                message: Text("Are you sure you want to remove this song from your favorites?"),
                primaryButton: .destructive(Text("Delete"), action: onDelete),
                secondaryButton: .cancel()
            )
        }
        .sheet(isPresented: $showShareDiscoverySheet) {
            ShareDiscoverySheet(song: song, onShare: {
                onUpdate?()
            })
        }
        .onAppear {
            loadReviewAndRating()
        }
        .onDisappear {
            // Cancel any pending save tasks
            saveTask?.cancel()
            
            // Only save if the note actually changed from the original
            if hasLoadedInitialData && userNote != originalNote {
                Task {
                    await profileViewModel.updateSongReview(song, review: userNote)
                    // Notify parent to refresh
                    await MainActor.run {
                        onUpdate?()
                    }
                }
            }
        }
    }
    
    private func loadReviewAndRating() {
        // Reset state for new song
        hasLoadedInitialData = false
        isLoadingReview = true
        isLoadingRating = true
        userNote = ""
        userRating = 0
        
        Task {
            // Check if song is already a favorite
            let isAlreadyFavorite = profileViewModel.favoriteSongs.contains { $0.id == song.id }
            
            // Load both review and rating concurrently
            async let reviewTask = profileViewModel.getSongReview(song)
            async let ratingTask = profileViewModel.getSongRating(song)
            
            let savedReview = await reviewTask ?? ""
            let savedRating = await ratingTask ?? 0
            
            await MainActor.run {
                isFavorite = isAlreadyFavorite
                userNote = savedReview
                originalNote = savedReview // Set original to compare against changes
                userRating = savedRating
                isLoadingReview = false
                isLoadingRating = false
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
        
        await profileViewModel.addFavoriteSong(song)
        await profileViewModel.fetchFavorites() // Refresh the favorites list
        
        await MainActor.run {
            isFavorite = true
            isAddingToFavorites = false
        }
    }
    
    private func toggleFavorite() async {
        if isFavorite {
            await profileViewModel.addFavoriteSong(song)
        } else {
            await profileViewModel.removeFavoriteSong(song)
        }
    }
} 