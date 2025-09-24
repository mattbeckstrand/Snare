import { serve } from "https://deno.land/std@0.177.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { corsHeaders } from "../_shared/cors.ts"
import { RateLimiter, RATE_LIMITS } from "../_shared/rate-limiter.ts"

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    // Create Supabase client with service role for rate limiting
    const supabaseServiceRole = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    )

    // Create user client for regular operations
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: req.headers.get('Authorization')! } } }
    )

    const { data: { user } } = await supabase.auth.getUser()
    if (!user) {
      return new Response(JSON.stringify({ error: "User not authenticated" }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 401,
      })
    }

    // Initialize rate limiter
    const rateLimiter = new RateLimiter(supabaseServiceRole, RATE_LIMITS.REPORT_SUBMISSION)
    
    // Check rate limit
    const rateLimitResult = await rateLimiter.checkRateLimit(user.id, 'report_submission')
    
    if (!rateLimitResult.allowed) {
      return new Response(JSON.stringify({ 
        error: 'Rate limit exceeded. You can submit up to 5 reports per hour.',
        retryAfter: rateLimitResult.resetTime,
        type: 'RATE_LIMIT_EXCEEDED'
      }), {
        headers: { 
          ...corsHeaders, 
          'Content-Type': 'application/json',
          'Retry-After': Math.ceil((rateLimitResult.resetTime! - Date.now()) / 1000).toString()
        },
        status: 429,
      })
    }
    
    const { review_id, reason, comments, content_type = 'review' } = await req.json()
    if (!review_id || !reason) {
      return new Response(JSON.stringify({ error: 'Missing required fields: review_id and reason' }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 400,
      })
    }

    // Validate reason
    const validReasons = [
      'spam',
      'harassment',
      'hate_speech',
      'inappropriate_content',
      'misinformation',
      'copyright_violation',
      'other'
    ]
    
    if (!validReasons.includes(reason)) {
      return new Response(JSON.stringify({ error: 'Invalid reason provided' }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 400,
      })
    }

    // Determine table based on content type
    const table = content_type === 'comment' ? 'comment_reports' : 
                 content_type === 'user' ? 'user_reports' : 'review_reports'
    
    const reportField = content_type === 'comment' ? 'comment_id' : 
                       content_type === 'user' ? 'reported_user_id' : 'review_id'

    const report = {
      [reportField]: review_id,
      reason,
      comments: comments || null,
      reported_by_user_id: user.id,
    }

    // Check for duplicate reports (prevent spam reporting same content)
    const { data: existingReport } = await supabase
      .from(table)
      .select('id')
      .eq(reportField, review_id)
      .eq('reported_by_user_id', user.id)
      .single()

    if (existingReport) {
      return new Response(JSON.stringify({ 
        error: 'You have already reported this content',
        type: 'DUPLICATE_REPORT'
      }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 409,
      })
    }

    const { error } = await supabase.from(table).insert(report)

    if (error) {
      console.error('Error inserting report:', error)
      throw error
    }

    // Return success with rate limit info
    return new Response(JSON.stringify({ 
      message: "Report submitted successfully",
      remainingReports: rateLimitResult.remainingRequests,
      resetTime: rateLimitResult.resetTime
    }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 200,
    })
  } catch (error) {
    console.error('Report submission error:', error)
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 500,
    })
  }
})