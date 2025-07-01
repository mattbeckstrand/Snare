import Foundation

// MARK: - Review Navigation Data
struct ReviewNavigationData {
    let currentIndex: Int
    let totalCount: Int
    let hasPrevious: Bool
    let hasNext: Bool
    let previousItem: Any?
    let nextItem: Any?
} 