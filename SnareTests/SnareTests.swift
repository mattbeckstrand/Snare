//
//  SnareTests.swift
//  SnareTests
//
//  Created by Matt Beckatrand on 7/1/25.
//

import Testing
@testable import Snare

struct SnareTests {

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
    }

    @Test func userFavorite_hasMeaningfulContent_withTextOnly() async throws {
        let favorite = makeFavorite(review: "Great album", rating: nil, metadata: nil)
        #expect(favorite.hasMeaningfulContent == true)
        #expect(favorite.hasAnyReviewSignal == true)
        #expect(favorite.isDiscoveryShare == false)
    }

    @Test func userFavorite_hasMeaningfulContent_withPositiveRating() async throws {
        let favorite = makeFavorite(review: nil, rating: 4.0, metadata: nil)
        #expect(favorite.hasMeaningfulContent == true)
        #expect(favorite.hasAnyReviewSignal == true)
    }

    @Test func userFavorite_hasAnyReviewSignal_withZeroRating() async throws {
        let favorite = makeFavorite(review: nil, rating: 0.0, metadata: nil)
        #expect(favorite.hasMeaningfulContent == false)
        #expect(favorite.hasAnyReviewSignal == true)
    }

    @Test func userFavorite_discoveryShareParsing() async throws {
        let discovery = makeFavorite(
            review: "Shared",
            rating: 3.0,
            metadata: #"{"share_type":"discovery"}"#
        )
        let normal = makeFavorite(
            review: "Shared",
            rating: 3.0,
            metadata: #"{"share_type":"review"}"#
        )
        #expect(discovery.isDiscoveryShare == true)
        #expect(normal.isDiscoveryShare == false)
    }

    @Test func submissionWithSong_primarySubmission_handlesEmpty() async throws {
        let entry = SubmissionWithSong(song: makeSong(), submitters: [], voteCount: 0)
        #expect(entry.primarySubmission == nil)
        #expect(entry.submitterCount == 0)
    }

    private func makeFavorite(review: String?, rating: Double?, metadata: String?) -> UserFavorite {
        UserFavorite(
            id: UUID(),
            userId: UUID().uuidString,
            itemType: "song",
            itemId: UUID().uuidString,
            displayOrder: 0,
            createdAt: Date(timeIntervalSince1970: 1_726_000_000),
            itemMetadata: metadata,
            title: "Fixture Song",
            artist: "Fixture Artist",
            album: "Fixture Album",
            review: review,
            rating: rating,
            user: nil,
            song: nil
        )
    }

    private func makeSong() -> Song {
        Song(
            id: UUID(),
            title: "Fixture Song",
            artist: "Fixture Artist",
            album: "Fixture Album",
            albumArtUrl: "",
            duration: 120,
            genre: nil,
            releaseDate: nil,
            createdAt: Date(timeIntervalSince1970: 1_726_000_000),
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil
        )
    }

}
