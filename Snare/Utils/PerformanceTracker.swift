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
        
        let emoji = duration < 1.0 ? "⚡" : duration < 3.0 ? "⏱️" : "🐌"
        print("\(emoji) [Perf] \(label): \(String(format: "%.2f", duration))s")
        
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
        
        let emoji = duration < 0.1 ? "⚡" : duration < 0.5 ? "⏱️" : "🐌"
        print("\(emoji) [Perf] \(label): \(String(format: "%.3f", duration))s")
        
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
    }
    
    /// Get average performance for an operation
    func getAverageTime(for label: String) -> TimeInterval? {
        guard let times = metrics[label], !times.isEmpty else { return nil }
        return times.reduce(0, +) / Double(times.count)
    }
    
    /// Print performance summary
    func printSummary() {
        print("\n📊 [Perf] Performance Summary:")
        print("================================")
        
        for (label, times) in metrics.sorted(by: { $0.key < $1.key }) {
            let average = times.reduce(0, +) / Double(times.count)
            let latest = times.last ?? 0
            print("  \(label):")
            print("    Latest: \(String(format: "%.2f", latest))s")
            print("    Average: \(String(format: "%.2f", average))s (\(times.count) samples)")
        }
        print("================================\n")
    }
} 