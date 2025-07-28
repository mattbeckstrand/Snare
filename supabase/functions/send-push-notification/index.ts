import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { create, verify } from "https://deno.land/x/djwt@v2.8/mod.ts"

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  console.log('🔔 [Edge Function] Request received:', req.method, req.url)
  
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    console.log('🔔 [Edge Function] Handling CORS preflight request')
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    console.log('🔔 [Edge Function] Creating Supabase client...')
    
    // Create Supabase client
    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    
    console.log('🔔 [Edge Function] Environment check:')
    console.log('  SUPABASE_URL:', supabaseUrl ? 'SET' : 'NOT SET')
    console.log('  SUPABASE_SERVICE_ROLE_KEY:', supabaseServiceKey ? 'SET' : 'NOT SET')
    
    if (!supabaseUrl || !supabaseServiceKey) {
      console.error('❌ [Edge Function] Missing Supabase environment variables')
      return new Response(
        JSON.stringify({ error: 'Missing Supabase configuration' }),
        { 
          status: 500, 
          headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
        }
      )
    }
    
    // Use service role key for database operations to bypass RLS
    const supabaseClient = createClient(supabaseUrl, supabaseServiceKey)

    console.log('🔔 [Edge Function] Parsing request body...')
    const { userId, title, body, type, data, badge } = await req.json()
    
    console.log('🔔 [Edge Function] Request data:', { userId, title, body, type, badge })

    // Validate required fields
    if (!userId || !title || !body) {
      console.error('❌ [Edge Function] Missing required fields:', { userId, title, body })
      return new Response(
        JSON.stringify({ error: 'Missing required fields: userId, title, body' }),
        { 
          status: 400, 
          headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
        }
      )
    }

    console.log('🔔 [Edge Function] Fetching device tokens for user:', userId)
    
    let userTokens: any[] = []
    
    try {
      // Get user's device tokens from the database
      const { data, error: tokenError } = await supabaseClient
        .from('user_device_tokens')
        .select('device_token')
        .eq('user_id', userId)

      console.log('🔔 [Edge Function] Database query result:')
      console.log('  Data:', data)
      console.log('  Error:', tokenError)

      if (tokenError) {
        console.error('❌ [Edge Function] Error fetching device tokens:', tokenError)
        return new Response(
          JSON.stringify({ error: 'Failed to fetch device tokens', details: tokenError.message }),
          { 
            status: 500, 
            headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
          }
        )
      }
      
      userTokens = data || []
      
    } catch (error) {
      console.error('❌ [Edge Function] Exception during database query:', error)
      return new Response(
        JSON.stringify({ error: 'Database query exception', details: error.message }),
        { 
          status: 500, 
          headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
        }
      )
    }

    console.log('🔔 [Edge Function] Found device tokens:', userTokens?.length || 0)

    if (!userTokens || userTokens.length === 0) {
      console.log('⚠️ [Edge Function] No device tokens found for user:', userId)
      return new Response(
        JSON.stringify({ message: 'No device tokens found for user' }),
        { 
          status: 200, 
          headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
        }
      )
    }

    console.log('🔔 [Edge Function] Sending push notifications to', userTokens.length, 'devices...')

    // Send push notification to each device token
    const results = await Promise.allSettled(
      userTokens.map(async ({ device_token }) => {
        console.log('🔔 [Edge Function] Sending to device token:', device_token.substring(0, 20) + '...')
        return await sendPushNotification({
          deviceToken: device_token,
          title,
          body,
          type,
          data,
          badge
        })
      })
    )

    // Process results and handle bad device tokens
    const successful = results.filter(result => result.status === 'fulfilled').length
    const failed = results.filter(result => result.status === 'rejected').length
    
    // Check for bad device tokens and remove them
    const badTokens: string[] = []
    results.forEach((result, index) => {
      if (result.status === 'fulfilled' && result.value.shouldRemoveToken) {
        badTokens.push(userTokens[index].device_token)
      }
    })
    
    // Remove bad device tokens from database
    if (badTokens.length > 0) {
      console.log('🔔 [Edge Function] Removing bad device tokens:', badTokens.length)
      try {
        await supabaseClient
          .from('user_device_tokens')
          .delete()
          .in('device_token', badTokens)
        console.log('✅ [Edge Function] Bad device tokens removed from database')
      } catch (error) {
        console.error('❌ [Edge Function] Failed to remove bad device tokens:', error)
      }
    }
    
    console.log('✅ [Edge Function] Push notifications completed:', { successful, failed })

    return new Response(
      JSON.stringify({ 
        message: `Push notifications sent: ${successful} successful, ${failed} failed`,
        successful,
        failed
      }),
      { 
        status: 200, 
        headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
      }
    )

  } catch (error) {
    console.error('❌ [Edge Function] Unhandled error:', error)
    return new Response(
      JSON.stringify({ error: 'Internal server error', details: error.message }),
      { 
        status: 500, 
        headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
      }
    )
  }
})

interface PushNotificationPayload {
  deviceToken: string
  title: string
  body: string
  type?: string
  data?: Record<string, any>
  badge?: number
}

async function sendPushNotification(payload: PushNotificationPayload) {
  const { deviceToken, title, body, type, data, badge } = payload

  console.log('🔔 [Edge Function] Constructing notification payload...')

  // Generate a unique notification ID for deep linking
  const notificationId = crypto.randomUUID()
  
  // Prepare deep link data based on notification type
  const deepLinkData = prepareDeepLinkData(type, data, notificationId)
  
  console.log('🔔 [Edge Function] Deep link data prepared:', deepLinkData)

  // Construct the notification payload with deep link data
  const notificationPayload = {
    aps: {
      alert: {
        title,
        body
      },
      badge: badge || 1,
      sound: 'default',
      category: type ? `${type.toUpperCase()}_CATEGORY` : 'DEFAULT',
      // Add deep link URL to the notification
      'url-args': [deepLinkData.deepLinkUrl]
    },
    // Include all the data needed for deep linking
    ...deepLinkData
  }

  console.log('🔔 [Edge Function] Checking APNs configuration...')
  
  // Debug: Log all available environment variables
  console.log('🔔 [Edge Function] Available environment variables:')
  console.log('APNS_KEY_ID:', Deno.env.get('APNS_KEY_ID') ? 'SET' : 'NOT SET')
  console.log('APNS_TEAM_ID:', Deno.env.get('APNS_TEAM_ID') ? 'SET' : 'NOT SET')
  console.log('APNS_BUNDLE_ID:', Deno.env.get('APNS_BUNDLE_ID') ? 'SET' : 'NOT SET')
  console.log('APNS_PRIVATE_KEY:', Deno.env.get('APNS_PRIVATE_KEY') ? 'SET' : 'NOT SET')
  console.log('APNS_URL:', Deno.env.get('APNS_URL') ? 'SET' : 'NOT SET')

  // Check if APNs configuration is available
  const apnsKeyId = Deno.env.get('APNS_KEY_ID')
  const apnsTeamId = Deno.env.get('APNS_TEAM_ID')
  const apnsPrivateKey = Deno.env.get('APNS_PRIVATE_KEY')
  const apnsBundleId = Deno.env.get('APNS_BUNDLE_ID')

  if (apnsKeyId && apnsTeamId && apnsPrivateKey && apnsBundleId) {
    console.log('🔔 [Edge Function] Using APNs for production')
    // Use APNs for production
    return await sendViaAPNs(deviceToken, notificationPayload)
  } else {
    console.log('🔔 [Edge Function] Using development mode (APNs not configured)')
    // For development/testing, just log the notification
    console.log('📱 [Edge Function] Development mode - would send notification:', {
      deviceToken: deviceToken.substring(0, 20) + '...',
      payload: notificationPayload
    })
    return { success: true, mode: 'development' }
  }
}

// Function to prepare deep link data based on notification type
function prepareDeepLinkData(type: string | undefined, data: Record<string, any> | undefined, notificationId: string) {
  const baseData = {
    notification_id: notificationId,
    type: type || 'unknown'
  }
  
  if (!data) {
    return {
      ...baseData,
      deepLinkUrl: `snare://notification/${notificationId}?type=${type || 'unknown'}`
    }
  }
  
  // Add all the data fields that might be needed for deep linking
  const deepLinkData = {
    ...baseData,
    // Review/Discovery data
    review_id: data.review_id || data.reviewId,
    content_type: data.content_type || data.contentType,
    content_id: data.content_id || data.contentId,
    content_title: data.content_title || data.contentTitle,
    
    // Comment data
    comment_id: data.comment_id || data.commentId,
    comment_content: data.comment_content || data.commentContent,
    
    // User data
    liker_id: data.liker_id || data.likerId,
    liker_name: data.liker_name || data.likerName,
    liker_avatar_url: data.liker_avatar_url || data.likerAvatarUrl,
    
    commenter_id: data.commenter_id || data.commenterId,
    commenter_name: data.commenter_name || data.commenterName,
    commenter_avatar_url: data.commenter_avatar_url || data.commenterAvatarUrl,
    
    follower_id: data.follower_id || data.followerId,
    follower_name: data.follower_name || data.followerName,
    follower_avatar_url: data.follower_avatar_url || data.followerAvatarUrl,
    
    reposter_id: data.reposter_id || data.reposterId,
    reposter_name: data.reposter_name || data.reposterName,
    reposter_avatar_url: data.reposter_avatar_url || data.reposterAvatarUrl,
    
    // Review metadata
    review_title: data.review_title || data.reviewTitle,
    review_type: data.review_type || data.reviewType
  }
  
  // Build the deep link URL with all relevant parameters
  const urlParams = new URLSearchParams()
  urlParams.append('type', type || 'unknown')
  
  // Add all non-null data to the URL parameters
  Object.entries(deepLinkData).forEach(([key, value]) => {
    if (value !== undefined && value !== null && key !== 'notification_id' && key !== 'type') {
      urlParams.append(key, String(value))
    }
  })
  
  const deepLinkUrl = `snare://notification/${notificationId}?${urlParams.toString()}`
  
  return {
    ...deepLinkData,
    deepLinkUrl
  }
}

async function sendViaAPNs(deviceToken: string, payload: any) {
  try {
    console.log('🔔 [Edge Function] Sending via APNs...')
    
    const apnsEnv = Deno.env.get('APNS_ENVIRONMENT') || 'production';
    const apnsUrl = apnsEnv === 'sandbox' 
      ? 'https://api.sandbox.push.apple.com' 
      : 'https://api.push.apple.com';
    const apnsKeyId = Deno.env.get('APNS_KEY_ID')!
    const apnsTeamId = Deno.env.get('APNS_TEAM_ID')!
    const apnsPrivateKey = Deno.env.get('APNS_PRIVATE_KEY')!
    const apnsBundleId = (apnsEnv === 'sandbox' && Deno.env.get('APNS_BUNDLE_ID_DEBUG')) 
      ? Deno.env.get('APNS_BUNDLE_ID_DEBUG')!
      : Deno.env.get('APNS_BUNDLE_ID')!;

    console.log('🔔 [Edge Function] Creating JWT for APNs...')

    // Create JWT token for APNs authentication
    const jwt = await createAPNsJWT(apnsKeyId, apnsTeamId, apnsPrivateKey)
    
    console.log('🔔 [Edge Function] Making APNs request...')
    console.log('🔔 [Edge Function] APNs URL:', apnsUrl)
    console.log('🔔 [Edge Function] APNs Bundle ID:', apnsBundleId)
    console.log('🔔 [Edge Function] Device Token (first 20 chars):', deviceToken.substring(0, 20))
    
    const headers = {
      'Authorization': `bearer ${jwt}`,
      'apns-topic': apnsBundleId,
      'apns-push-type': 'alert',
      'Content-Type': 'application/json'
    }
    
    console.log('🔔 [Edge Function] Request headers:', {
      'Authorization': `bearer ${jwt.substring(0, 50)}...`,
      'apns-topic': apnsBundleId,
      'apns-push-type': 'alert',
      'Content-Type': 'application/json'
    })
    
    const response = await fetch(`${apnsUrl}/3/device/${deviceToken}`, {
      method: 'POST',
      headers: headers,
      body: JSON.stringify(payload)
    })

    if (response.ok) {
      console.log('✅ [Edge Function] APNs request successful')
      return { success: true, mode: 'apns' }
    } else {
      const errorText = await response.text()
      console.error('❌ [Edge Function] APNs error:', response.status, errorText)
      
      // Handle specific APNs errors
      if (response.status === 400 && errorText.includes('BadDeviceToken')) {
        console.log('⚠️ [Edge Function] Bad device token detected - should be removed from database')
        return { success: false, error: 'BadDeviceToken', shouldRemoveToken: true }
      }
      
      return { success: false, error: errorText }
    }
  } catch (error) {
    console.error('❌ [Edge Function] APNs send error:', error)
    return { success: false, error: error.message }
  }
}

async function createAPNsJWT(keyId: string, teamId: string, privateKey: string): Promise<string> {
  try {
    console.log('🔔 [Edge Function] Creating JWT token...')
    console.log('🔔 [Edge Function] Key ID length:', keyId?.length || 0)
    console.log('🔔 [Edge Function] Team ID length:', teamId?.length || 0)
    console.log('🔔 [Edge Function] Private key length:', privateKey?.length || 0)
    console.log('🔔 [Edge Function] Private key starts with:', privateKey?.substring(0, 50) || 'N/A')
    
    // Convert PEM private key to CryptoKey
    const pemHeader = '-----BEGIN PRIVATE KEY-----'
    const pemFooter = '-----END PRIVATE KEY-----'
    
    let cleanKey = privateKey
      .replace(pemHeader, '')
      .replace(pemFooter, '')
      .replace(/\s/g, '')
    
    console.log('🔔 [Edge Function] Cleaned key length:', cleanKey.length)
    
    const keyData = Uint8Array.from(atob(cleanKey), c => c.charCodeAt(0))
    
    const cryptoKey = await crypto.subtle.importKey(
      'pkcs8',
      keyData,
      {
        name: 'ECDSA',
        namedCurve: 'P-256'
      },
      false,
      ['sign']
    )
    
    const header = {
      alg: 'ES256',
      kid: keyId
    }
    
    const payload = {
      iss: teamId,
      iat: Math.floor(Date.now() / 1000)
    }
    
    console.log('🔔 [Edge Function] JWT header:', header)
    console.log('🔔 [Edge Function] JWT payload:', payload)
    
    // Create JWT
    const jwt = await create(header, payload, cryptoKey)
    
    console.log('✅ [Edge Function] JWT created successfully')
    console.log('🔔 [Edge Function] JWT length:', jwt.length)
    console.log('🔔 [Edge Function] JWT starts with:', jwt.substring(0, 50))
    
    return jwt
    
  } catch (error) {
    console.error('❌ [Edge Function] JWT creation error:', error)
    console.error('❌ [Edge Function] Error details:', error.message)
    
    // Fallback to development mode if JWT creation fails
    console.log('⚠️ [Edge Function] Falling back to development mode due to JWT error')
    return 'development-mode-jwt'
  }
} 