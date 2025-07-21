import SwiftUI

/// A bottom sheet that shows all reviews for a song.
struct SongReviewsSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @State private var reviews: [UserFavorite] = []
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    
    var body: some View {
        NavigationView {
            Group {
                if isLoading {
                    ProgressView("Loading reviews…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if reviews.isEmpty {
                    Text("No reviews yet")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    List(reviews) { review in
                        ReviewRow(review: review)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Reviews")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear(perform: loadReviews)
    }
    
    private func loadReviews() {
        Task {
            do {
                let fetched = try await UnifiedReviewService.shared.fetchReviewsForSong(song, limit: 50)
                await MainActor.run {
                    self.reviews = fetched
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load reviews"
                    self.isLoading = false
                }
            }
        }
    }
}

// MARK: - Review Row
private struct ReviewRow: View {
    let review: UserFavorite
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                if let user = review.user, let userID = UUID(uuidString: user.id) {
                    NavigationLink(destination: UserProfileView(userID: userID)) {
                        ProfileAvatar.small(avatarUrl: user.avatar_url)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar.small(avatarUrl: review.user?.avatar_url ?? "")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(review.user?.display_name ?? review.user?.username ?? "Unknown")
                        .font(.headline)
                    if let rating = review.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<5, id: \.self) { index in
                                let lower = Double(index)
                                let symbol: String = {
                                    if rating >= lower + 1.0 {
                                        return "star.fill"
                                    } else if rating >= lower + 0.5 {
                                        return "star.leadinghalf.filled"
                                    } else {
                                        return "star"
                                    }
                                }()
                                Image(systemName: symbol)
                                    .appTextStyle(.caption)
                                    .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
                            }
                        }
                    }
                }
                Spacer()
            }
            if let reviewText = review.review, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.body)
                    .foregroundColor(.primary)
            }
        }
        .padding(.vertical, 8)
    }
} 
