import SwiftUI

// Notification for refreshing home feed
extension Notification.Name {
    static let refreshHomeFeed = Notification.Name("refreshHomeFeed")
}

struct QuickReviewModal: View {
    let song: Song
    @Binding var isPresented: Bool
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    
    @State private var rating: Int = 0
    @State private var reviewText: String = ""
    @State private var isSubmitting: Bool = false
    @State private var showSuccessIndicator: Bool = false
    @State private var hasLoadedExistingData = false
    @State private var originalReview: String = ""
    @State private var originalRating: Int = 0
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground)
                    .ignoresSafeArea()
                
                if showSuccessIndicator {
                    successView
                } else {
                    reviewForm
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(.primary)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Share") {
                        submitReview()
                    }
                    .disabled(rating == 0 || isSubmitting)
                    .fontWeight(.semibold)
                    .foregroundColor(rating > 0 && !isSubmitting ? .blue : .gray)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            loadExistingReviewAndRating()
        }
    }
    
    private var reviewForm: some View {
        VStack(spacing: 0) {
            // Song preview - more compact
            songPreview
                .padding(.horizontal, 24)
                .padding(.top, 20)
            
            Spacer()
            
            // Rating section - centered and prominent
            VStack(spacing: 20) {
                Text("Rate this song")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundColor(.primary)
                
                HStack(spacing: 16) {
                    ForEach(1...5, id: \.self) { star in
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                rating = star
                            }
                        }) {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 32))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                        .scaleEffect(star <= rating ? 1.0 : 0.9)
                        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: rating)
                    }
                }
                
                if rating > 0 {
                    Text(ratingDescription)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            
            Spacer()
            
            // Review text section - simplified
            VStack(spacing: 16) {
                Text("Add a comment")
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundColor(.primary)
                
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.systemGray6).opacity(0.5))
                        .frame(height: 100)
                    
                    if reviewText.isEmpty {
                        Text("Share your thoughts...")
                            .font(.system(size: 16, design: .rounded))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                    }
                    
                    TextEditor(text: $reviewText)
                        .font(.system(size: 16, design: .rounded))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.clear)
                        .scrollContentBackground(.hidden)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
    }
    
    private var songPreview: some View {
        HStack(spacing: 12) {
            // Album art
            CachedAsyncImage(urlString: song.albumArtUrl) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                    )
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            // Song info
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.systemGray6).opacity(0.3))
        .cornerRadius(12)
    }
    
    private var successView: some View {
        VStack(spacing: 32) {
            Spacer()
            
            // Success animation
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.1))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 50))
                    .foregroundColor(.green)
            }
            .scaleEffect(showSuccessIndicator ? 1.0 : 0.5)
            .opacity(showSuccessIndicator ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: showSuccessIndicator)
            
            VStack(spacing: 8) {
                Text("Review Shared!")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text("Your review is now visible to your followers")
                    .font(.system(size: 16, design: .rounded))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Spacer()
        }
        .padding(.horizontal, 32)
    }
    
    private var ratingDescription: String {
        switch rating {
        case 1: return "Didn't like it"
        case 2: return "It was okay"
        case 3: return "Liked it"
        case 4: return "Really liked it"
        case 5: return "Loved it!"
        default: return ""
        }
    }
    
    private func submitReview() {
        guard rating > 0 || !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { 
            isPresented = false
            return 
        }
        
        // Check if anything actually changed
        let finalReview = reviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        let reviewChanged = finalReview != originalReview
        let ratingChanged = rating != originalRating
        
        guard reviewChanged || ratingChanged else {
            isPresented = false
            return
        }
        
        isSubmitting = true
        
        Task {
            do {
                // Add to favorites first if not already added
                await profileViewModel.addFavoriteSong(song)
                
                // Update both review and rating if they changed
                if reviewChanged && ratingChanged {
                    // Use the combined method for efficiency
                    try await ReviewService.shared.updateSongReviewAndRating(
                        song, 
                        review: finalReview.isEmpty ? nil : finalReview, 
                        rating: rating > 0 ? rating : nil
                    )
                } else if reviewChanged {
                    await profileViewModel.updateSongReview(song, review: finalReview)
                } else if ratingChanged {
                    await profileViewModel.updateSongRating(song, rating: rating)
                }
                
                // Refresh the home feed to show the new post immediately
                NotificationCenter.default.post(name: .refreshHomeFeed, object: nil)
                
                await MainActor.run {
                    showSuccessIndicator = true
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        isPresented = false
                    }
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    // Handle error - could show an alert
                    print("Failed to submit review: \(error)")
                }
            }
        }
    }
    
    private func loadExistingReviewAndRating() {
        guard !hasLoadedExistingData else { return }
        
        Task {
            // Load existing review and rating concurrently
            async let existingReview = profileViewModel.getSongReview(song)
            async let existingRating = profileViewModel.getSongRating(song)
            
            let reviewResult = await existingReview ?? ""
            let ratingResult = await existingRating ?? 0
            
            await MainActor.run {
                reviewText = reviewResult
                originalReview = reviewResult
                rating = ratingResult
                originalRating = ratingResult
                hasLoadedExistingData = true
            }
        }
    }
}

// MARK: - Quick Album Review Modal
struct QuickAlbumReviewModal: View {
    let album: Album
    @Binding var isPresented: Bool
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    
    @State private var rating: Int = 0
    @State private var reviewText: String = ""
    @State private var isSubmitting = false
    @State private var showSuccessIndicator = false
    @State private var hasLoadedExistingData = false
    @State private var originalReview: String = ""
    @State private var originalRating: Int = 0
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground)
                    .ignoresSafeArea()
                
                if showSuccessIndicator {
                    albumSuccessView
                } else {
                    albumReviewForm
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(.primary)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Share") {
                        submitReview()
                    }
                    .foregroundColor(.blue)
                    .disabled(isSubmitting || (rating == 0 && reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            loadExistingReviewAndRating()
        }
    }
    
    private var albumReviewForm: some View {
        VStack(spacing: 0) {
            // Album preview
            albumPreview
                .padding(.horizontal, 24)
                .padding(.top, 20)
            
            Spacer()
            
            // Rating section
            VStack(spacing: 20) {
                Text("Rate this album")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundColor(.primary)
                
                HStack(spacing: 16) {
                    ForEach(1...5, id: \.self) { star in
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                rating = star
                            }
                        }) {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 30))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
            }
            .padding(.vertical, 32)
            
            // Review text field
            VStack(alignment: .leading, spacing: 12) {
                Text("Add a review (optional)")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                
                TextField("What did you think of this album?", text: $reviewText, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(3...6)
            }
            .padding(.horizontal, 24)
            
            Spacer()
        }
    }
    
    private var albumPreview: some View {
        HStack(spacing: 12) {
            // Album art
            CachedAsyncImage(urlString: album.artworkUrl) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .overlay(
                        Image(systemName: "opticaldisc")
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                    )
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            // Album info
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(album.artist)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
        }
    }
    
    private var albumSuccessView: some View {
        VStack(spacing: 32) {
            Spacer()
            
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.1))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 50))
                    .foregroundColor(.green)
            }
            .scaleEffect(showSuccessIndicator ? 1.0 : 0.5)
            .opacity(showSuccessIndicator ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: showSuccessIndicator)
            
            VStack(spacing: 8) {
                Text("Review Shared!")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Your album review is now visible to your followers")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Spacer()
        }
        .padding(.horizontal, 32)
    }
    
    private func loadExistingReviewAndRating() {
        guard !hasLoadedExistingData else { return }
        
        Task {
            async let existingReview = profileViewModel.getAlbumReview(album)
            async let existingRating = profileViewModel.getAlbumRating(album)
            
            let reviewResult = await existingReview ?? ""
            let ratingResult = await existingRating ?? 0
            
            await MainActor.run {
                reviewText = reviewResult
                originalReview = reviewResult
                rating = ratingResult
                originalRating = ratingResult
                hasLoadedExistingData = true
            }
        }
    }
    
    private func submitReview() {
        guard rating > 0 || !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            isPresented = false
            return
        }
        
        let finalReview = reviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        let reviewChanged = finalReview != originalReview
        let ratingChanged = rating != originalRating
        
        guard reviewChanged || ratingChanged else {
            isPresented = false
            return
        }
        
        isSubmitting = true
        
        Task {
            do {
                await profileViewModel.addFavoriteAlbum(album)
                
                if reviewChanged && ratingChanged {
                    try await ReviewService.shared.updateAlbumReviewAndRating(
                        album,
                        review: finalReview.isEmpty ? nil : finalReview,
                        rating: rating > 0 ? rating : nil
                    )
                } else if reviewChanged {
                    await profileViewModel.updateAlbumReview(album, review: finalReview)
                } else if ratingChanged {
                    await profileViewModel.updateAlbumRating(album, rating: rating)
                }
                
                NotificationCenter.default.post(name: .refreshHomeFeed, object: nil)
                
                await MainActor.run {
                    showSuccessIndicator = true
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        isPresented = false
                    }
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    print("Failed to submit album review: \(error)")
                }
            }
        }
    }
}

// MARK: - Quick Artist Review Modal
struct QuickArtistReviewModal: View {
    let artistName: String
    @Binding var isPresented: Bool
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    
    @State private var rating: Int = 0
    @State private var reviewText: String = ""
    @State private var isSubmitting = false
    @State private var showSuccessIndicator = false
    @State private var hasLoadedExistingData = false
    @State private var originalReview: String = ""
    @State private var originalRating: Int = 0
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground)
                    .ignoresSafeArea()
                
                if showSuccessIndicator {
                    artistSuccessView
                } else {
                    artistReviewForm
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(.primary)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Share") {
                        submitReview()
                    }
                    .foregroundColor(.blue)
                    .disabled(isSubmitting || (rating == 0 && reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            loadExistingReviewAndRating()
        }
    }
    
    private var artistReviewForm: some View {
        VStack(spacing: 0) {
            // Artist preview
            artistPreview
                .padding(.horizontal, 24)
                .padding(.top, 20)
            
            Spacer()
            
            // Rating section
            VStack(spacing: 20) {
                Text("Rate this artist")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundColor(.primary)
                
                HStack(spacing: 16) {
                    ForEach(1...5, id: \.self) { star in
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                rating = star
                            }
                        }) {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 30))
                                .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                        }
                    }
                }
            }
            .padding(.vertical, 32)
            
            // Review text field
            VStack(alignment: .leading, spacing: 12) {
                Text("Add a review (optional)")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                
                TextField("What do you think of this artist?", text: $reviewText, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(3...6)
            }
            .padding(.horizontal, 24)
            
            Spacer()
        }
    }
    
    private var artistPreview: some View {
        HStack(spacing: 12) {
            // Artist placeholder
            Rectangle()
                .fill(Color(.systemGray5))
                .overlay(
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.gray)
                )
                .frame(width: 50, height: 50)
                .cornerRadius(8)
            
            // Artist info
            VStack(alignment: .leading, spacing: 2) {
                Text(artistName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text("Artist")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
    }
    
    private var artistSuccessView: some View {
        VStack(spacing: 32) {
            Spacer()
            
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.1))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 50))
                    .foregroundColor(.green)
            }
            .scaleEffect(showSuccessIndicator ? 1.0 : 0.5)
            .opacity(showSuccessIndicator ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: showSuccessIndicator)
            
            VStack(spacing: 8) {
                Text("Review Shared!")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Your artist review is now visible to your followers")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Spacer()
        }
        .padding(.horizontal, 32)
    }
    
    private func loadExistingReviewAndRating() {
        guard !hasLoadedExistingData else { return }
        
        Task {
            async let existingReview = profileViewModel.getArtistReview(artistName)
            async let existingRating = profileViewModel.getArtistRating(artistName)
            
            let reviewResult = await existingReview ?? ""
            let ratingResult = await existingRating ?? 0
            
            await MainActor.run {
                reviewText = reviewResult
                originalReview = reviewResult
                rating = ratingResult
                originalRating = ratingResult
                hasLoadedExistingData = true
            }
        }
    }
    
    private func submitReview() {
        guard rating > 0 || !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            isPresented = false
            return
        }
        
        let finalReview = reviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        let reviewChanged = finalReview != originalReview
        let ratingChanged = rating != originalRating
        
        guard reviewChanged || ratingChanged else {
            isPresented = false
            return
        }
        
        isSubmitting = true
        
        Task {
            do {
                await profileViewModel.addFavoriteArtist(artistName)
                
                if reviewChanged && ratingChanged {
                    try await ReviewService.shared.updateArtistReviewAndRating(
                        artistName,
                        review: finalReview.isEmpty ? nil : finalReview,
                        rating: rating > 0 ? rating : nil
                    )
                } else if reviewChanged {
                    await profileViewModel.updateArtistReview(artistName, review: finalReview)
                } else if ratingChanged {
                    await profileViewModel.updateArtistRating(artistName, rating: rating)
                }
                
                NotificationCenter.default.post(name: .refreshHomeFeed, object: nil)
                
                await MainActor.run {
                    showSuccessIndicator = true
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        isPresented = false
                    }
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    print("Failed to submit artist review: \(error)")
                }
            }
        }
    }
} 