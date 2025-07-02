import Foundation
import SwiftUI

@MainActor
class ReviewManager: ObservableObject {
    static let shared = ReviewManager()
    
    @Published var error: String?
    
    private let reviewService = ReviewService.shared
    private let loadingStateManager = LoadingStateManager.shared
    
    private init() {}
    
    // MARK: - Unified Review Operations
    
    func updateReview<T>(for item: T, review: String, rating: Int? = nil) async throws {
        loadingStateManager.startLoading("review_update", message: "Updating review...")
        defer { loadingStateManager.stopLoading("review_update") }
        
        do {
            switch item {
            case let song as Song:
                if let rating = rating {
                    try await reviewService.updateSongReviewAndRating(song, review: review.isEmpty ? nil : review, rating: rating > 0 ? rating : nil)
                } else {
                    try await reviewService.updateSongReview(song, review: review)
                }
            case let album as Album:
                if let rating = rating {
                    try await reviewService.updateAlbumReviewAndRating(album, review: review.isEmpty ? nil : review, rating: rating > 0 ? rating : nil)
                } else {
                    try await reviewService.updateAlbumReview(album, review: review)
                }
            case let artist as String:
                if let rating = rating {
                    try await reviewService.updateArtistReviewAndRating(artist, review: review.isEmpty ? nil : review, rating: rating > 0 ? rating : nil)
                } else {
                    try await reviewService.updateArtistReview(artist, review: review)
                }
            default:
                throw ReviewError.unsupportedType
            }
            
            // Clear any previous errors on success
            self.error = nil
            
        } catch {
            let errorMessage = "Failed to update review: \(error.localizedDescription)"
            self.error = errorMessage
            loadingStateManager.setError(errorMessage, for: "review_update")
            throw error
        }
    }
    
    func updateRating<T>(for item: T, rating: Int) async throws {
        loadingStateManager.startLoading("rating_update", message: "Updating rating...")
        defer { loadingStateManager.stopLoading("rating_update") }
        
        do {
            switch item {
            case let song as Song:
                try await reviewService.updateSongRating(song, rating: rating)
            case let album as Album:
                try await reviewService.updateAlbumRating(album, rating: rating)
            case let artist as String:
                try await reviewService.updateArtistRating(artist, rating: rating)
            default:
                throw ReviewError.unsupportedType
            }
            
            self.error = nil
            
        } catch {
            let errorMessage = "Failed to update rating: \(error.localizedDescription)"
            self.error = errorMessage
            loadingStateManager.setError(errorMessage, for: "rating_update")
            throw error
        }
    }
    
    func getReview<T>(for item: T) async -> String? {
        do {
            switch item {
            case let song as Song:
                return try await reviewService.getSongReview(song)
            case let album as Album:
                return try await reviewService.getAlbumReview(album)
            case let artist as String:
                return try await reviewService.getArtistReview(artist)
            default:
                return nil
            }
        } catch {
            self.error = "Failed to load review: \(error.localizedDescription)"
            return nil
        }
    }
    
    func getRating<T>(for item: T) async -> Int? {
        do {
            switch item {
            case let song as Song:
                return try await reviewService.getSongRating(song)
            case let album as Album:
                return try await reviewService.getAlbumRating(album)
            case let artist as String:
                return try await reviewService.getArtistRating(artist)
            default:
                return nil
            }
        } catch {
            self.error = "Failed to load rating: \(error.localizedDescription)"
            return nil
        }
    }
    
    func deleteReview<T>(for item: T) async throws {
        loadingStateManager.startLoading("review_delete", message: "Deleting review...")
        defer { loadingStateManager.stopLoading("review_delete") }
        
        do {
            switch item {
            case let song as Song:
                try await reviewService.deleteSongReview(song)
            case let album as Album:
                try await reviewService.deleteAlbumReview(album)
            case let artist as String:
                try await reviewService.deleteArtistReview(artist)
            default:
                throw ReviewError.unsupportedType
            }
            
            self.error = nil
            
        } catch {
            let errorMessage = "Failed to delete review: \(error.localizedDescription)"
            self.error = errorMessage
            loadingStateManager.setError(errorMessage, for: "review_delete")
            throw error
        }
    }
    
    func loadReviewData<T>(for item: T) async -> (review: String, rating: Int) {
        loadingStateManager.startLoading("review_load", message: "Loading review...")
        defer { loadingStateManager.stopLoading("review_load") }
        
        async let reviewTask = getReview(for: item)
        async let ratingTask = getRating(for: item)
        
        let review = await reviewTask ?? ""
        let rating = await ratingTask ?? 0
        
        return (review: review, rating: rating)
    }
    
    func clearError() {
        error = nil
        loadingStateManager.clearError()
    }
}

enum ReviewError: LocalizedError {
    case unsupportedType
    
    var errorDescription: String? {
        switch self {
        case .unsupportedType:
            return "Unsupported item type for review"
        }
    }
}