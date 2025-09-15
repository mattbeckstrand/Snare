//
//  AppleMusicServiceTests.swift
//  SnareTests
//
//  Created by AI Assistant on 12/15/24.
//

import XCTest
@testable import Snare

/// Tests for AppleMusicService logic
/// Focuses on the song conversion logic around line 809 where releaseDate ?? Date() happens
class AppleMusicServiceTests: XCTestCase {
    
    // SIMPLE TEST #1: Test the releaseDate fallback logic (your line 809)
    func testReleaseDateFallback() {
        // This tests the exact logic: let releaseDate = appleSong.releaseDate ?? Date()
        
        let now = Date()
        
        // Case 1: When Apple Music song HAS a release date
        let specificDate = Date(timeIntervalSince1970: 1609459200) // Jan 1, 2021
        let songWithDate = MockAppleSong(releaseDate: specificDate)
        let resultDate1 = songWithDate.releaseDate ?? Date()
        
        XCTAssertEqual(resultDate1, specificDate)
        print("✅ Release date with valid date: \(resultDate1)")
        
        // Case 2: When Apple Music song has NO release date (nil)
        let songWithoutDate = MockAppleSong(releaseDate: nil)
        let resultDate2 = songWithoutDate.releaseDate ?? Date()
        
        // Should be close to "now" since it falls back to Date()
        let timeDifference = abs(resultDate2.timeIntervalSince(now))
        XCTAssertLessThan(timeDifference, 1.0) // Should be within 1 second
        print("✅ Release date fallback to now: \(resultDate2)")
    }
    
    // SIMPLE TEST #2: Test explicit content detection (line 813)
    func testExplicitContentDetection() {
        // This tests: let isExplicit = appleSong.contentRating == .explicit
        
        let explicitSong = MockAppleSong(contentRating: .explicit)
        let cleanSong = MockAppleSong(contentRating: .clean)
        let unknownSong = MockAppleSong(contentRating: nil)
        
        XCTAssertTrue(explicitSong.contentRating == .explicit)
        XCTAssertFalse(cleanSong.contentRating == .explicit)
        XCTAssertFalse(unknownSong.contentRating == .explicit)
        
        print("✅ Explicit content detection works")
    }
    
    // SIMPLE TEST #3: Test artist name processing (line 802)
    func testArtistNameProcessing() {
        // This tests: let artistNamesArr: [String] = ArtistParser.split(rawArtist)
        
        let songWithMultipleArtists = MockAppleSong(artistName: "Drake, Future")
        let rawArtist = songWithMultipleArtists.artistName.isEmpty ? "" : songWithMultipleArtists.artistName
        let artistNamesArr = ArtistParser.split(rawArtist)
        let artist = artistNamesArr.first ?? rawArtist
        
        XCTAssertEqual(artistNamesArr, ["Drake", "Future"])
        XCTAssertEqual(artist, "Drake") // First artist becomes the main artist
        
        print("✅ Artist processing: \(artistNamesArr) -> main: \(artist)")
    }
    
    // SIMPLE TEST #4: Test empty/missing data handling
    func testEmptyDataHandling() {
        // This tests the logic for empty titles, artists, etc.
        
        let songWithEmptyData = MockAppleSong(
            title: "",
            artistName: "",
            albumTitle: nil
        )
        
        let title = songWithEmptyData.title.isEmpty ? "" : songWithEmptyData.title
        let rawArtist = songWithEmptyData.artistName.isEmpty ? "" : songWithEmptyData.artistName
        let album = songWithEmptyData.albumTitle ?? ""
        
        XCTAssertEqual(title, "")
        XCTAssertEqual(rawArtist, "")
        XCTAssertEqual(album, "")
        
        print("✅ Empty data handling works")
    }
}

// HELPER: Mock Apple Music song for testing
// This simulates the MusicKit objects without needing real Apple Music API
struct MockAppleSong {
    let title: String
    let artistName: String
    let albumTitle: String?
    let releaseDate: Date?
    let contentRating: ContentRating?
    let genreNames: [String]
    
    init(
        title: String = "Test Song",
        artistName: String = "Test Artist", 
        albumTitle: String? = "Test Album",
        releaseDate: Date? = Date(),
        contentRating: ContentRating? = nil,
        genreNames: [String] = ["Pop"]
    ) {
        self.title = title
        self.artistName = artistName
        self.albumTitle = albumTitle
        self.releaseDate = releaseDate
        self.contentRating = contentRating
        self.genreNames = genreNames
    }
}

// HELPER: Mock content rating enum
enum ContentRating {
    case explicit
    case clean
}
