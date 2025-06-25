import Foundation

struct Artist: Identifiable, Codable, Hashable {
    let id: String // Spotify ID, Apple Music ID, etc.
    let name: String
    let artworkURL: String?
    let genres: [String]?

    // Conformance to Identifiable
    var stableId: UUID {
        let urlNamespace = UUID(uuidString: "6ba7b811-9dad-11d1-80b4-00c04fd430c8")!
        return UUIDv5.namespaceUUID(namespace: urlNamespace, name: "artist:\(id)")
    }
} 
