import Foundation

/// Generates deterministic UUIDs for songs and albums based on normalized content
struct CanonicalIDService {
    private static let songNamespace = UUID(uuidString: "550e8400-e29b-41d4-a716-446655440000")!
    private static let albumNamespace = UUID(uuidString: "550e8400-e29b-41d4-a716-446655440001")!
    
    /// Generate canonical song ID from normalized content
    static func songID(title: String, artist: String, album: String, duration: Double? = nil) -> UUID {
        let normalizedTitle = normalize(title)
        let normalizedArtist = extractPrimaryArtist(artist)
        let normalizedAlbum = normalize(album)
        
        // Include duration for disambiguation if provided (rounded to avoid micro-differences)
        let durationComponent = duration.map { String(Int($0.rounded())) } ?? ""
        
        let contentKey = "\(normalizedTitle)|\(normalizedArtist)|\(normalizedAlbum)|\(durationComponent)"
        return UUIDv5.namespaceUUID(namespace: songNamespace, name: contentKey)
    }
    
    /// Generate canonical album ID from normalized content
    static func albumID(title: String, artist: String) -> UUID {
        let normalizedTitle = normalize(title)
        let normalizedArtist = extractPrimaryArtist(artist)
        
        let contentKey = "\(normalizedTitle)|\(normalizedArtist)"
        return UUIDv5.namespaceUUID(namespace: albumNamespace, name: contentKey)
    }
    
    // MARK: - Normalization Helpers
    
    private static func normalize(_ text: String) -> String {
        return text
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression) // Collapse whitespace
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current) // Handle accents
    }
    
    private static func extractPrimaryArtist(_ artistString: String) -> String {
        // Split on common collaborator indicators and take the first artist
        let separators = [" feat.", " ft.", " featuring ", " feat ", " ft ", " & ", " and ", ", "]
        
        var result = artistString
        for separator in separators {
            if let range = result.lowercased().range(of: separator.lowercased()) {
                result = String(result[..<range.lowerBound])
                break
            }
        }
        
        return normalize(result)
    }
}
