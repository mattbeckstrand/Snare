import { serve } from "https://deno.land/std@0.177.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { corsHeaders } from "../_shared/cors.ts"

console.log("create-comment-report function running...")

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: req.headers.get('Authorization')! } } }
    )

    const { data: { user } } = await supabase.auth.getUser()
    if (!user) {
      throw new Error("User not authenticated")
    }
    
    const { comment_id, reason, comments } = await req.json()
    if (!comment_id || !reason) {
      return new Response(JSON.stringify({ error: 'Missing required fields: comment_id and reason' }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 400,
      })
    }

    const report = {
      comment_id,
      reason,
      comments: comments || null,
      reported_by_user_id: user.id,
    }

    const { error } = await supabase.from('comment_reports').insert(report)

    if (error) {
      console.error('Error inserting comment report:', error)
      throw error
    }

    return new Response(JSON.stringify({ message: "Comment report submitted successfully" }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 200,
    })
  } catch (error) {
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 400,
    })
  }
})
