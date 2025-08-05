import Foundation
import SwiftUI

// MARK: - NavigationRequest
struct NavigationRequest: Identifiable {
    enum Destination {
        case review(String)
        case discovery(String)
        case profile(UUID)
        case comment(String) // For comment detail navigation
        // Add more as needed
    }
    let id = UUID()
    let destination: Destination
    let requiredTab: Int? // e.g., 0 for Home
    let requiresSheetDismissal: Bool
    let asyncValidation: (() async -> Bool)?
}

// MARK: - NavigationCoordinator
@MainActor
class NavigationCoordinator: ObservableObject {
    static let shared = NavigationCoordinator()
    @Published var currentRequest: NavigationRequest? = nil
    private var queue: [NavigationRequest] = []
    private var isProcessing = false

    private init() {}

    func enqueue(_ request: NavigationRequest) {
        queue.append(request)
        processNext()
    }

    private func processNext() {
        guard !isProcessing, currentRequest == nil, let next = queue.first else { return }
        isProcessing = true
        Task {
            // If async validation is required, run it first
            if let validation = next.asyncValidation {
                let isValid = await validation()
                if !isValid {
                    // Remove invalid request and process next
                    queue.removeFirst()
                    isProcessing = false
                    processNext()
                    return
                }
            }
            // Set as current request
            await MainActor.run {
                self.currentRequest = next
            }
        }
    }

    func markRequestComplete() {
        if !queue.isEmpty { queue.removeFirst() }
        currentRequest = nil
        isProcessing = false
        processNext()
    }

    func clearAll() {
        queue.removeAll()
        currentRequest = nil
        isProcessing = false
    }
} 