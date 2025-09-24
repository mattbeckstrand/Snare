import Foundation

/// Client-side rate limiter to prevent excessive API calls
/// This is a backup to server-side rate limiting
class RateLimiter {
    static let shared = RateLimiter()
    
    private var requestCounts: [String: [Date]] = [:]
    private let queue = DispatchQueue(label: "rate-limiter", attributes: .concurrent)
    
    private init() {}
    
    /// Rate limit configurations
    enum RateLimit {
        case reportSubmission    // 5 per hour
        case reviewCreation     // 20 per hour  
        case commentCreation    // 50 per hour
        case userSearch         // 100 per 15 minutes
        case friendRequest      // 10 per hour
        case passwordReset      // 3 per 15 minutes
        
        var maxRequests: Int {
            switch self {
            case .reportSubmission: return 5
            case .reviewCreation: return 20
            case .commentCreation: return 50
            case .userSearch: return 100
            case .friendRequest: return 10
            case .passwordReset: return 3
            }
        }
        
        var windowDuration: TimeInterval {
            switch self {
            case .reportSubmission, .reviewCreation, .friendRequest:
                return 60 * 60 // 1 hour
            case .commentCreation:
                return 60 * 60 // 1 hour
            case .userSearch, .passwordReset:
                return 15 * 60 // 15 minutes
            }
        }
        
        var key: String {
            switch self {
            case .reportSubmission: return "report_submission"
            case .reviewCreation: return "review_creation"
            case .commentCreation: return "comment_creation"
            case .userSearch: return "user_search"
            case .friendRequest: return "friend_request"
            case .passwordReset: return "password_reset"
            }
        }
    }
    
    /// Check if a request is allowed under the rate limit
    /// - Parameters:
    ///   - rateLimit: The type of rate limit to check
    ///   - userId: Optional user ID for user-specific rate limiting
    /// - Returns: Result with success/failure and remaining requests
    func checkRateLimit(_ rateLimit: RateLimit, userId: String? = nil) -> RateLimitResult {
        return queue.sync {
            let key = makeKey(rateLimit: rateLimit, userId: userId)
            let now = Date()
            let windowStart = now.addingTimeInterval(-rateLimit.windowDuration)
            
            // Get existing requests for this key
            var requests = requestCounts[key] ?? []
            
            // Remove requests outside the current window
            requests = requests.filter { $0 > windowStart }
            
            // Check if we're at the limit
            if requests.count >= rateLimit.maxRequests {
                let oldestRequest = requests.min() ?? now
                let resetTime = oldestRequest.addingTimeInterval(rateLimit.windowDuration)
                
                return RateLimitResult(
                    allowed: false,
                    remainingRequests: 0,
                    resetTime: resetTime,
                    message: getRateLimitMessage(rateLimit)
                )
            }
            
            // Add current request
            requests.append(now)
            requestCounts[key] = requests
            
            // Clean up old entries periodically
            if Int.random(in: 1...100) == 1 {
                cleanupOldEntries()
            }
            
            return RateLimitResult(
                allowed: true,
                remainingRequests: rateLimit.maxRequests - requests.count,
                resetTime: now.addingTimeInterval(rateLimit.windowDuration),
                message: nil
            )
        }
    }
    
    /// Record a successful request (call this after the API call succeeds)
    func recordRequest(_ rateLimit: RateLimit, userId: String? = nil) {
        // Already recorded in checkRateLimit, but this method exists for explicit tracking if needed
    }
    
    /// Reset rate limits for a specific type (useful for testing or admin override)
    func resetRateLimit(_ rateLimit: RateLimit, userId: String? = nil) {
        queue.async(flags: .barrier) {
            let key = self.makeKey(rateLimit: rateLimit, userId: userId)
            self.requestCounts.removeValue(forKey: key)
        }
    }
    
    /// Get the current status for a rate limit without affecting it
    func getRateLimitStatus(_ rateLimit: RateLimit, userId: String? = nil) -> RateLimitResult {
        return queue.sync {
            let key = makeKey(rateLimit: rateLimit, userId: userId)
            let now = Date()
            let windowStart = now.addingTimeInterval(-rateLimit.windowDuration)
            
            let requests = (requestCounts[key] ?? []).filter { $0 > windowStart }
            let remaining = max(0, rateLimit.maxRequests - requests.count)
            
            return RateLimitResult(
                allowed: remaining > 0,
                remainingRequests: remaining,
                resetTime: now.addingTimeInterval(rateLimit.windowDuration),
                message: remaining == 0 ? getRateLimitMessage(rateLimit) : nil
            )
        }
    }
    
    // MARK: - Private Methods
    
    private func makeKey(rateLimit: RateLimit, userId: String?) -> String {
        if let userId = userId {
            return "\(rateLimit.key)_\(userId)"
        }
        return rateLimit.key
    }
    
    private func getRateLimitMessage(_ rateLimit: RateLimit) -> String {
        switch rateLimit {
        case .reportSubmission:
            return "You can only submit 5 reports per hour. Please wait before submitting another report."
        case .reviewCreation:
            return "You can only create 20 reviews per hour. Please wait before creating another review."
        case .commentCreation:
            return "You can only create 50 comments per hour. Please wait before commenting again."
        case .userSearch:
            return "Too many searches. Please wait a moment before searching again."
        case .friendRequest:
            return "You can only send 10 friend requests per hour. Please wait before sending more."
        case .passwordReset:
            return "You can only request 3 password resets per 15 minutes. Please wait before trying again."
        }
    }
    
    private func cleanupOldEntries() {
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60) // 24 hours ago
        
        for (key, requests) in requestCounts {
            let recentRequests = requests.filter { $0 > cutoff }
            if recentRequests.isEmpty {
                requestCounts.removeValue(forKey: key)
            } else {
                requestCounts[key] = recentRequests
            }
        }
    }
}

// MARK: - Supporting Types

struct RateLimitResult {
    let allowed: Bool
    let remainingRequests: Int
    let resetTime: Date
    let message: String?
    
    var timeUntilReset: TimeInterval {
        return max(0, resetTime.timeIntervalSinceNow)
    }
    
    var formattedResetTime: String {
        let minutes = Int(timeUntilReset / 60)
        let seconds = Int(timeUntilReset.truncatingRemainder(dividingBy: 60))
        
        if minutes > 0 {
            return "\(minutes)m \(seconds)s"
        } else {
            return "\(seconds)s"
        }
    }
}

enum RateLimitError: LocalizedError {
    case rateLimitExceeded(RateLimitResult)
    
    var errorDescription: String? {
        switch self {
        case .rateLimitExceeded(let result):
            return result.message
        }
    }
}