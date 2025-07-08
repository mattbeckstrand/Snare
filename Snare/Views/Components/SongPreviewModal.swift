import SwiftUI

struct SongPreviewModal: View {
    let song: Song
    let isOwner: Bool
    @Binding var isPresented: Bool
    
    // Callback actions
    let onAddReview: () -> Void
    let onViewDetails: () -> Void
    let onShare: () -> Void
    let onAddToFavorites: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var showReviewModal = false
    @State private var myReview: String? = nil
    @State private var myRating: Double? = nil
    @State private var communityReviews: [UserFavorite] = []
    @State private var isLoadingReviews = true
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Song content (hero header)
                heroHeader
                
                // Details row
                detailsRow
                
                // Action buttons
                actionButtons
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color(.systemBackground))
        .presentationDetents([.large, .medium])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showReviewModal) {
            UnifiedReviewView.create(
                for: song,
                isPresented: $showReviewModal,
                onSuccess: {
                    Task {
                        await ProfileViewModel.shared.fetchFavorites()
                        loadReviewData()
                    }
                }
            )
        }
        .task {
            loadReviewData()
        }
    }
    
    // MARK: - Hero Header
    private var heroHeader: some View {
        VStack(spacing: 20) {
            ZStack {
                // Album artwork only (no gradient frame)
                MusicArtworkView(song: song)
                    .frame(width: 180, height: 180)
                    .cornerRadius(8)
                    .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
            }

            // Song info
            VStack(spacing: 6) {
                Text(song.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                Text(song.artist)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)

                Text(song.album)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
            }
            .padding(.horizontal, 40)
        }
        .padding(.top, 8)
    }

    // MARK: - Details Row
    private var detailsRow: some View {
        Button(action: onViewDetails) {
            HStack {
                Text("Song Info")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.horizontal, 24)
    }
    
    private var actionButtons: some View {
        VStack(spacing: 16) {
            // Primary action: Add Review
            Button(action: { showReviewModal = true }) {
                HStack {
                    Image(systemName: "star.fill")
                    Text("Add Review")
                        .fontWeight(.semibold)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.accentColor)
                .cornerRadius(14)
            }
            
            // Secondary actions row (icon only)
            HStack(spacing: 24) {
                secondaryIconButton(systemName: "heart", action: onAddToFavorites)
                secondaryIconButton(systemName: "square.and.arrow.up", action: onShare)
            }
            .font(.system(size: 22))
            
            // Your review section
            if let rating = myRating, myReview != nil || rating > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Your Review")
                            .font(.system(size: 17, weight: .semibold))
                        Spacer()
                        Button("Edit") { showReviewModal = true }
                            .font(.system(size: 15, weight: .medium))
                    }
                    if rating > 0 {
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
                                    .font(.system(size: 16))
                                    .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
                            }
                        }
                    }
                    if let text = myReview, !text.isEmpty {
                        Text(text)
                            .font(.system(size: 15))
                            .foregroundColor(.primary)
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
            }
            
            // Community reviews section
            if !communityReviews.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Community Reviews")
                        .font(.system(size: 17, weight: .semibold))
                    ForEach(communityReviews.prefix(5)) { fav in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                if let user = fav.user {
                                    ProfileAvatar.small(avatarUrl: user.avatar_url)
                                    Text(user.display_name ?? user.username ?? "Someone")
                                        .font(.system(size: 14, weight: .semibold))
                                }
                                Spacer()
                                if let rating = fav.rating, rating > 0 {
                                    HStack(spacing: 1) {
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
                                                .font(.system(size: 10))
                                                .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
                                        }
                                    }
                                }
                            }
                            if let text = fav.review, !text.isEmpty {
                                Text(text)
                                    .font(.system(size: 14))
                            }
                        }
                        .padding(8)
                        .background(Color(.systemGray6).opacity(0.6))
                        .cornerRadius(10)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 44)
    }
    
    // Helper for secondary icon buttons
    private func secondaryIconButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20))
                .frame(width: 50, height: 50)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // Simplified review data loading
    private func loadReviewData() {
        Task {
            isLoadingReviews = true
            let data = await UnifiedReviewService.shared.loadReviewData(for: song)
            let communityReviewsData = try? await UnifiedReviewService.shared.fetchReviewsForSong(song, limit: 15)
            
            await MainActor.run {
                myReview = data.review.isEmpty ? nil : data.review
                myRating = data.rating > 0 ? data.rating : nil
                
                if let reviews = communityReviewsData,
                   let currentId = AuthService.shared.session?.user.id {
                    communityReviews = reviews.filter { $0.userId != currentId.uuidString }
                } else {
                    communityReviews = communityReviewsData ?? []
                }
                
                isLoadingReviews = false
            }
        }
    }
} 
