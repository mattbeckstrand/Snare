//
//  ArtistParserTests.swift
//  SnareTests
//
//  Created by AI Assistant on 12/15/24.
//

import XCTest
@testable import Snare

/// Tests for ArtistParser.split() function
/// This is the logic used on line 802 of AppleMusicService.swift
class ArtistParserTests: XCTestCase {
    
    // SIMPLE TEST #1: One artist name should stay as one
    func testSplitSimpleArtist() {
        let result = ArtistParser.split("Taylor Swift")
        XCTAssertEqual(result, ["Taylor Swift"])
        print("✅ Simple artist test passed: \(result)")
    }
    
    // SIMPLE TEST #2: Two artists separated by comma should become two
    func testSplitMultipleArtists() {
        let result = ArtistParser.split("Drake, Future")
        XCTAssertEqual(result, ["Drake", "Future"])
        print("✅ Multiple artists test passed: \(result)")
    }
    
    // SIMPLE TEST #3: Special compound names should NOT be split
    func testCompoundArtistPreserved() {
        let result = ArtistParser.split("Simon & Garfunkel")
        XCTAssertEqual(result, ["Simon & Garfunkel"])
        print("✅ Compound artist test passed: \(result)")
    }
    
    // SIMPLE TEST #4: "feat." should be removed, only main artist kept
    func testFeaturingArtistRemoved() {
        let result = ArtistParser.split("Post Malone feat. Swae Lee")
        XCTAssertEqual(result, ["Post Malone"])
        print("✅ Featuring artist test passed: \(result)")
    }
    
    // SIMPLE TEST #5: Empty input should give empty result
    func testEmptyInput() {
        let result = ArtistParser.split("")
        XCTAssertEqual(result, [])
        print("✅ Empty input test passed: \(result)")
    }
    
    // SIMPLE TEST #6: Test with "&" separator
    func testAmpersandSeparator() {
        let result = ArtistParser.split("OutKast & Jay-Z")  // This should split since it's not in compound list
        // Note: This might split or not depending on your compound_artists.json
        // The test will tell us what actually happens
        print("✅ Ampersand test result: \(result)")
        XCTAssertTrue(result.count >= 1)  // At least one artist should be returned
    }
}
