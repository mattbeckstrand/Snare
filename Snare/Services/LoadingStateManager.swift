import SwiftUI
import Combine

@MainActor
class LoadingStateManager: ObservableObject {
    static let shared = LoadingStateManager()
    
    @Published var isLoading: Bool = false
    @Published var loadingMessage: String = ""
    @Published var error: String?
    
    private var activeOperations: Set<String> = []
    private var operationMessages: [String: String] = [:]
    
    private init() {}
    
    func startLoading(_ operation: String, message: String = "Loading...") {
        activeOperations.insert(operation)
        operationMessages[operation] = message
        updateState()
    }
    
    func stopLoading(_ operation: String) {
        activeOperations.remove(operation)
        operationMessages.removeValue(forKey: operation)
        updateState()
    }
    
    func setError(_ error: String, for operation: String? = nil) {
        self.error = error
        
        if let operation = operation {
            activeOperations.remove(operation)
            operationMessages.removeValue(forKey: operation)
        } else {
            activeOperations.removeAll()
            operationMessages.removeAll()
        }
        
        updateState()
    }
    
    func clearError() {
        self.error = nil
    }
    
    private func updateState() {
        isLoading = !activeOperations.isEmpty
        
        // Show the most recent loading message
        if let lastOperation = activeOperations.last,
           let message = operationMessages[lastOperation] {
            loadingMessage = message
        } else {
            loadingMessage = ""
        }
        
        // Clear error when starting new operations
        if isLoading && error != nil {
            error = nil
        }
    }
    
    // Convenience methods for common operations
    func startMusicSync() {
        startLoading("music_sync", message: "Syncing your music...")
    }
    
    func stopMusicSync() {
        stopLoading("music_sync")
    }
    
    func startArtworkLoading() {
        startLoading("artwork", message: "Loading artwork...")
    }
    
    func stopArtworkLoading() {
        stopLoading("artwork")
    }
    
    func startHistoryLoading() {
        startLoading("history", message: "Loading listening history...")
    }
    
    func stopHistoryLoading() {
        stopLoading("history")
    }
}