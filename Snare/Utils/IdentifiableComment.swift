import SwiftUI

// Wrapper to make Codable comments Identifiable for SwiftUI sheets
struct IdentifiableComment: Identifiable {
    let id: UUID
    let comment: Codable
    
    init(_ comment: Codable) {
        if let reviewComment = comment as? ReviewComment {
            self.id = reviewComment.id
        } else if let discoveryComment = comment as? DiscoveryComment {
            self.id = discoveryComment.id
        } else {
            self.id = UUID()
        }
        self.comment = comment
    }
} 