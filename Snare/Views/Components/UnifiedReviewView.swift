import SwiftUI

struct UnifiedReviewView<Item>: View {
    let item: Item
    let title: String
    let subtitle: String?
    let artworkView: AnyView
    
    @StateObject private var reviewManager = ReviewManager.shared
    @StateObject private var loadingStateManager = LoadingStateManager.shared
    
    @State private var review: String = ""
    @State private var rating: Int = 0
    @State private var originalReview: String = ""
    @State private var originalRating: Int = 0
    @State private var hasLoadedData = false
    @State private var saveTask: Task<Void, Never>?
    
    var body: some View {
        VStack(spacing: 0) {
            // Header with artwork and info
            HStack(spacing: 16) {
                artworkView
                    .frame(width: 120, height: 120)
                    .cornerRadius(12)
                    .shadow(radius: 4)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                    
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    Spacer()
                }
                
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .background(
                LinearGradient(
                    gradient: Gradient(colors: [Color.white, Color(.systemGray6).opacity(0.3)]),
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            
            // Content
            ScrollView {
                VStack(spacing: 24) {
                    // Rating section
                    ratingSection
                    
                    // Review section
                    reviewSection
                    
                    Spacer(minLength: 100)
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
            }
        }
        .loadingOverlay {
            Task { await loadReviewData() }
        }
        .onAppear {
            if !hasLoadedData {
                Task { await loadReviewData() }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("")
    }
    
    private var ratingSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "star.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.amber)
                
                Text("Your Rating")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
            }
            
            HStack(spacing: 12) {
                ForEach(1...5, id: \.self) { star in
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            rating = star
                            saveRatingWithDelay()
                        }
                    }) {
                        Image(systemName: star <= rating ? "star.fill" : "star")
                            .font(.system(size: 28))
                            .foregroundColor(star <= rating ? .amber : .secondary.opacity(0.3))
                    }
                }
                
                Spacer()
                
                if rating > 0 {
                    Text("\(rating)/5")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(20)
        .background(Color(.systemGray6).opacity(0.3))
        .cornerRadius(16)
    }
    
    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.blue)
                
                Text("Your Review")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
            }
            
            ZStack(alignment: .topLeading) {
                if review.isEmpty {
                    Text("Share your thoughts about this \(getItemTypeName())...")
                        .foregroundColor(.secondary.opacity(0.7))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 8)
                        .font(.system(size: 16))
                }
                
                TextEditor(text: $review)
                    .frame(minHeight: 120, maxHeight: 200)
                    .background(Color.clear)
                    .font(.system(size: 16))
                    .onChange(of: review) { _ in
                        saveReviewWithDelay()
                    }
            }
            .padding(16)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color(.systemGray4), lineWidth: 1)
            )
        }
        .padding(20)
        .background(Color(.systemGray6).opacity(0.3))
        .cornerRadius(16)
    }
    
    private func loadReviewData() async {
        guard !hasLoadedData else { return }
        
        let data = await reviewManager.loadReviewData(for: item)
        
        await MainActor.run {
            review = data.review
            originalReview = data.review
            rating = data.rating
            originalRating = data.rating
            hasLoadedData = true
        }
    }
    
    private func saveReviewWithDelay() {
        saveTask?.cancel()
        
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000) // 1.5 second delay
            if !Task.isCancelled && review != originalReview {
                do {
                    try await reviewManager.updateReview(for: item, review: review)
                    await MainActor.run {
                        originalReview = review
                    }
                } catch {
                    // Error handling is done in ReviewManager
                }
            }
        }
    }
    
    private func saveRatingWithDelay() {
        saveTask?.cancel()
        
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 second delay
            if !Task.isCancelled && rating != originalRating {
                do {
                    try await reviewManager.updateRating(for: item, rating: rating)
                    await MainActor.run {
                        originalRating = rating
                    }
                } catch {
                    // Error handling is done in ReviewManager
                }
            }
        }
    }
    
    private func getItemTypeName() -> String {
        switch item {
        case is Song:
            return "song"
        case is Album:
            return "album"
        case is String:
            return "artist"
        default:
            return "item"
        }
    }
}

// MARK: - Convenience Initializers

extension UnifiedReviewView where Item == Song {
    init(song: Song) {
        self.item = song
        self.title = song.title
        self.subtitle = song.artist
        self.artworkView = AnyView(MusicArtworkView(song: song))
    }
}

extension UnifiedReviewView where Item == Album {
    init(album: Album) {
        self.item = album
        self.title = album.title
        self.subtitle = album.artist
        self.artworkView = AnyView(
            AsyncImage(url: URL(string: album.artworkUrl)) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.title)
                            .foregroundColor(.secondary)
                    )
            }
        )
    }
}

extension UnifiedReviewView where Item == String {
    init(artist: String) {
        self.item = artist
        self.title = artist
        self.subtitle = nil
        self.artworkView = AnyView(
            Circle()
                .fill(LinearGradient(
                    gradient: Gradient(colors: [.blue.opacity(0.3), .purple.opacity(0.3)]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay(
                    Text(String(artist.prefix(2)).uppercased())
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.primary)
                )
        )
    }
}

// MARK: - Color Extensions

extension Color {
    // static let amber = Color(red: 1.0, green: 0.75, blue: 0.0) // Duplicate moved to ViewExtensions.swift
}