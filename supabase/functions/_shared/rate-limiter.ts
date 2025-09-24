import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

interface RateLimit {
  userId: string
  endpoint: string
  requests: number
  windowStart: number
}

interface RateLimitConfig {
  maxRequests: number
  windowMs: number
  skipSuccessfulRequests?: boolean
}

export class RateLimiter {
  private supabase: any
  private config: RateLimitConfig
  private windowMs: number

  constructor(supabaseClient: any, config: RateLimitConfig) {
    this.supabase = supabaseClient
    this.config = config
    this.windowMs = config.windowMs
  }

  async checkRateLimit(userId: string, endpoint: string): Promise<{ allowed: boolean; remainingRequests?: number; resetTime?: number }> {
    const now = Date.now()
    const windowStart = Math.floor(now / this.windowMs) * this.windowMs
    const rateLimitKey = `${userId}:${endpoint}:${windowStart}`

    try {
      // Get current rate limit data
      const { data: existing } = await this.supabase
        .from('rate_limits')
        .select('*')
        .eq('user_id', userId)
        .eq('endpoint', endpoint)
        .eq('window_start', windowStart)
        .single()

      let currentRequests = 0
      
      if (existing) {
        currentRequests = existing.requests
        
        // Check if limit exceeded
        if (currentRequests >= this.config.maxRequests) {
          const resetTime = windowStart + this.windowMs
          return {
            allowed: false,
            remainingRequests: 0,
            resetTime
          }
        }

        // Increment counter
        await this.supabase
          .from('rate_limits')
          .update({ requests: currentRequests + 1 })
          .eq('id', existing.id)
      } else {
        // Create new rate limit record
        await this.supabase
          .from('rate_limits')
          .insert({
            user_id: userId,
            endpoint: endpoint,
            requests: 1,
            window_start: windowStart
          })
        currentRequests = 1
      }

      return {
        allowed: true,
        remainingRequests: this.config.maxRequests - currentRequests,
        resetTime: windowStart + this.windowMs
      }

    } catch (error) {
      console.error('Rate limit check failed:', error)
      // Fail open - allow request if rate limiting fails
      return { allowed: true }
    }
  }

  async cleanup(): Promise<void> {
    // Clean up old rate limit records (older than 1 hour)
    const cutoff = Date.now() - (60 * 60 * 1000)
    
    await this.supabase
      .from('rate_limits')
      .delete()
      .lt('window_start', cutoff)
  }
}

// Rate limit configurations for different endpoints
export const RATE_LIMITS = {
  REPORT_SUBMISSION: {
    maxRequests: 5,     // 5 reports per hour
    windowMs: 60 * 60 * 1000  // 1 hour
  },
  REVIEW_CREATION: {
    maxRequests: 20,    // 20 reviews per hour
    windowMs: 60 * 60 * 1000  // 1 hour
  },
  COMMENT_CREATION: {
    maxRequests: 50,    // 50 comments per hour
    windowMs: 60 * 60 * 1000  // 1 hour
  },
  USER_SEARCH: {
    maxRequests: 100,   // 100 searches per 15 minutes
    windowMs: 15 * 60 * 1000  // 15 minutes
  },
  FRIEND_REQUEST: {
    maxRequests: 10,    // 10 friend requests per hour
    windowMs: 60 * 60 * 1000  // 1 hour
  },
  PASSWORD_RESET: {
    maxRequests: 3,     // 3 attempts per 15 minutes
    windowMs: 15 * 60 * 1000  // 15 minutes
  }
}