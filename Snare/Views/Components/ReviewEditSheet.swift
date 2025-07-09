import SwiftUI

// MARK: - Review Edit Sheet
struct ReviewEditSheet: View {
    let review: UserFavorite
    var onDismiss: () -> Void
    var onSave: (String, Double?) -> Void
    @State private var editedReviewText: String
    @State private var editedRating: Double
    @State private var isSaving = false
    @StateObject private var reviewService = UnifiedReviewService.shared
    @Environment(\.presentationMode) private var presentationMode
    
    init(review: UserFavorite, onDismiss: @escaping () -> Void, onSave: @escaping (String, Double?) -> Void) {
        self.review = review
        self.onDismiss = onDismiss
        self.onSave = onSave
        _editedReviewText = State(initialValue: review.review ?? "")
        _editedRating = State(initialValue: review.rating ?? 0)
    }
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Star rating with half steps
                    StarRatingSliderView(
                        rating: $editedRating,
                        size: 32,
                        onRatingChanged: { _ in }
                    )
                    .padding(.top, 32)
                    .frame(maxWidth: .infinity, alignment: .center)
                    
                    // Text editor
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $editedReviewText)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundColor(.primary)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.white)
                                    .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
                            )
                            .frame(minHeight: 120)
                        if editedReviewText.isEmpty {
                            Text("Write your review...")
                                .font(.system(size: 16, weight: .regular))
                                .foregroundColor(.secondary)
                                .padding(.leading, 20)
                                .padding(.top, 20)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }
                .padding()
                .background(Color.white.ignoresSafeArea())
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button("Cancel") {
                        onDismiss()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.1))
                    )
                    Spacer()
                    Button(action: saveReview) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 32)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color.blue)
                                )
                        }
                    }
                    .disabled(isSaving)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                .background(Color.white.ignoresSafeArea())
            }
            .navigationBarHidden(true)
        }
    }
    
    private func saveReview() {
        isSaving = true
        Task {
            do {
                let trimmedText = editedReviewText.trimmingCharacters(in: .whitespacesAndNewlines)
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        try await reviewService.updateReview(for: song, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                case "album":
                    if let album = review.toAlbum() {
                        try await reviewService.updateReview(for: album, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                case "artist":
                    if let artist = review.title {
                        try await reviewService.updateReview(for: artist, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                default:
                    break
                }
                await MainActor.run {
                    isSaving = false
                    onSave(trimmedText, editedRating > 0 ? editedRating : nil)
                    presentationMode.wrappedValue.dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                }
            }
        }
    }
} 