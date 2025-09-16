import Foundation

/// Performance tracking utility to measure and log operation timing
@MainActor
class PerformanceTracker {
    static let shared = PerformanceTracker()
    
    // Store recent performance metrics for analysis
    private var metrics: [String: [TimeInterval]] = [:]
    private let maxMetricsPerOperation = 10
    
    private init() {}
    
    /// Time an async operation and log the result
    static func time<T>(_ label: String, _ operation: () async throws -> T) async rethrows -> T {
        let startTime = Date()
        let result = try await operation()
        let duration = Date().timeIntervalSince(startTime)
        
        await shared.recordMetric(label: label, duration: duration)
        
        return result
    }
    
    /// Time a synchronous operation and log the result
    static func timeSync<T>(_ label: String, _ operation: () throws -> T) rethrows -> T {
        let startTime = Date()
        let result = try operation()
        let duration = Date().timeIntervalSince(startTime)
        
        Task { @MainActor in
            await shared.recordMetric(label: label, duration: duration)
        }
        
        return result
    }
    
    /// Record a metric for later analysis
    private func recordMetric(label: String, duration: TimeInterval) {
        if metrics[label] == nil {
            metrics[label] = []
        }
        
        metrics[label]?.append(duration)
        
        // Keep only recent metrics
        if let count = metrics[label]?.count, count > maxMetricsPerOperation {
            metrics[label]?.removeFirst()
        }

        // Print timing in milliseconds for ad-hoc performance reviews (flag-gated)
        if PerformanceFeatures.enablePerfLogging {
            let ms = duration * 1000
            print(String(format: "PERF %@: %.1f ms", label, ms))
        }
    }
    
    /// Get average performance for an operation
    func getAverageTime(for label: String) -> TimeInterval? {
        guard let times = metrics[label], !times.isEmpty else { return nil }
        return times.reduce(0, +) / Double(times.count)
    }
    
    /// Print performance summary
    func printSummary() {
        // Performance summary disabled
    }
} 