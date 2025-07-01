import SwiftUI

struct QuickReviewModal: View {
    let song: Song
    @Binding var isPresented: Bool
    let onReviewSubmitted: () -> Void
    
    @State private var rating: Int = 0
    @State private var reviewText: String = ""
    @State private var isSubmitting: Bool = false
    @State private var showSuccessIndicator: Bool = false
    
    @ObservedObject private var profileViewModel = ProfileViewModel.shared
    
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
            .navigationTitle("Add Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Post") {
                        submitReview()
                    }
                    .disabled(rating == 0 || isSubmitting)
                    .fontWeight(.semibold)
                }
            }
        }
    }
    
    private var reviewForm: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Song preview
                songPreview
                
                // Rating section
                ratingSection
                
                // Review text section
                reviewTextSection
                
                Spacer(minLength: 100)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
        }
    }
    
    private var songPreview: some View {
        HStack(spacing: 16) {
            // Smaller album art
            CachedAsyncImage(urlString: song.albumArtUrl) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(.systemGray5))
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 20))
                            .foregroundColor(.gray)
                    )
            }
            .frame(width: 60, height: 60)
            .cornerRadius(8)
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text(song.album)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .background(Color(.systemGray6).opacity(0.5))
        .cornerRadius(12)
    }
    
    private var ratingSection: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Your Rating")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                Spacer()
            }
            
            HStack(spacing: 12) {
                ForEach(1...5, id: \.self) { star in
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.1)) {
                            rating = star
                        }
                    }) {
                        Image(systemName: star <= rating ? "star.fill" : "star")
                            .font(.system(size: 28))
                            .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.4))
                    }
                    .scaleEffect(star <= rating ? 1.1 : 1.0)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: rating)
                }
            }
            
            if rating > 0 {
                Text(ratingDescription)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
    
    private var reviewTextSection: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Share Your Thoughts")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                Spacer()
                Text("Optional")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
            }
            
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray6).opacity(0.5))
                    .frame(height: 120)
                
                if reviewText.isEmpty {
                    Text("What did you think of this song? Share your thoughts...")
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
    }
    
    private var successView: some View {
        VStack(spacing: 24) {
            Spacer()
            
            // Success animation
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.1))
                    .frame(width: 120, height: 120)
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.green)
            }
            .scaleEffect(showSuccessIndicator ? 1.0 : 0.5)
            .opacity(showSuccessIndicator ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: showSuccessIndicator)
            
            VStack(spacing: 8) {
                Text("Review Posted!")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text("Your review has been shared with your followers")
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
        guard rating > 0 else { return }
        
        isSubmitting = true
        
        Task {
            do {
                // Add to favorites first if not already added
                await profileViewModel.addFavoriteSong(song)
                
                // Update rating
                await profileViewModel.updateSongRating(song, rating: rating)
                
                // Update review if provided
                if !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    await profileViewModel.updateSongReview(song, review: reviewText)
                }
                
                await MainActor.run {
                    isSubmitting = false
                    withAnimation(.easeInOut(duration: 0.3)) {
                        showSuccessIndicator = true
                    }
                    
                    // Auto-dismiss after showing success
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        onReviewSubmitted()
                    }
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    // Handle error - could show error alert here
                    print("Error submitting review: \(error)")
                }
            }
        }
    }
} 