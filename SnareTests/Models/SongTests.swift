//
//  SongTests.swift
//  SnareTests
//
//  Created by AI Assistant on 12/15/24.
//

import XCTest
@testable import Snare

/// Tests for Song model - making sure it creates correctly and decodes JSON properly
class SongTests: XCTestCase {
    
    // SIMPLE TEST #1: Create a song and check its properties work
    func testSongCreation() {
        let songId = UUID()
        let song = Song(
            id: songId,
            title: "Test Song",
            artist: "Test Artist", 
            album: "Test Album",
            albumArtUrl: "https://example.com/art.jpg",
            duration: 180.0,
            genre: "Pop",
            releaseDate: Date(),
            createdAt: Date(),
            spotifyId: "spotify123",
            appleMusicId: "apple123",
            previewUrl: "https://example.com/preview.mp3",
            externalUrls: ["spotify": "https://open.spotify.com/track/123"],
            playedAt: nil,
            isrc: "USRC17607839",
            artistIDs: ["artist1"],
            artistNames: ["Test Artist"],
            isExplicit: false
        )
        
        // Check basic properties
        XCTAssertEqual(song.id, songId)
        XCTAssertEqual(song.title, "Test Song")
        XCTAssertEqual(song.artist, "Test Artist")
        XCTAssertEqual(song.isExplicit, false)
        
        // Check computed property artworkURL works
        XCTAssertNotNil(song.artworkURL)
        XCTAssertEqual(song.artworkURL?.absoluteString, "https://example.com/art.jpg")
        
        print("✅ Song creation test passed")
    }
    
    // SIMPLE TEST #2: Test that artworkURL returns nil for bad URLs
    func testArtworkURLWithBadURL() {
        let song = Song(
            id: UUID(),
            title: "Test",
            artist: "Test",
            album: "Test",
            albumArtUrl: "not-a-url",  // This is NOT a valid HTTP URL
            duration: 180.0,
            genre: nil,
            releaseDate: nil,
            createdAt: Date(),
            spotifyId: nil,
            appleMusicId: nil,
            previewUrl: nil,
            externalUrls: nil,
            playedAt: nil,
            isrc: nil,
            artistIDs: nil,
            artistNames: nil,
            isExplicit: nil
        )
        
        // Should return nil because "not-a-url" doesn't start with "http"
        XCTAssertNil(song.artworkURL)
        print("✅ Bad artwork URL test passed")
    }
    
    // SIMPLE TEST #3: Test JSON decoding (this catches backend changes!)
    func testSongJSONDecoding() {
        let json = """
        {
            "id": "123e4567-e89b-12d3-a456-426614174000",
            "title": "JSON Test Song",
            "artist": "JSON Test Artist",
            "album": "JSON Test Album",
            "album_art_url": "https://example.com/json-art.jpg",
            "duration": 240.5,
            "genre": "Rock",
            "created_at": "2024-01-01T00:00:00Z",
            "spotify_id": "spotify456",
            "apple_music_id": "apple456",
            "is_explicit": true
        }
        """
        
        let data = json.data(using: .utf8)!
        
        do {
            let song = try JSONDecoder().decode(Song.self, from: data)
            
            XCTAssertEqual(song.title, "JSON Test Song")
            XCTAssertEqual(song.artist, "JSON Test Artist")
            XCTAssertEqual(song.duration, 240.5)
            XCTAssertEqual(song.isExplicit, true)
            XCTAssertEqual(song.spotifyId, "spotify456")
            XCTAssertEqual(song.appleMusicId, "apple456")
            
            print("✅ JSON decoding test passed: \(song.title)")
            
        } catch {
            XCTFail("JSON decoding failed: \(error)")
        }
    }
    
    // SIMPLE TEST #4: Test JSON with missing optional fields
    func testSongJSONWithMissingFields() {
        let minimalJSON = """
        {
            "id": "123e4567-e89b-12d3-a456-426614174000",
            "title": "Minimal Song",
            "artist": "Minimal Artist", 
            "album": "Minimal Album",
            "album_art_url": "",
            "duration": 120.0,
            "created_at": "2024-01-01T00:00:00Z"
        }
        """
        
        let data = minimalJSON.data(using: .utf8)!
        
        do {
            let song = try JSONDecoder().decode(Song.self, from: data)
            
            XCTAssertEqual(song.title, "Minimal Song")
            XCTAssertNil(song.genre)  // Should be nil since not provided
            XCTAssertNil(song.spotifyId)  // Should be nil since not provided
            XCTAssertNil(song.isExplicit)  // Should be nil since not provided
            
            print("✅ Minimal JSON test passed")
            
        } catch {
            XCTFail("Minimal JSON decoding failed: \(error)")
        }
    }
}
