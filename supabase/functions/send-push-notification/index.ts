import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    // Create Supabase client
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      {
        global: {
          headers: { Authorization: req.headers.get('Authorization')! },
        },
      }
    )

    const { userId, title, body, type, data, badge } = await req.json()

    // Validate required fields
    if (!userId || !title || !body) {
      return new Response(
        JSON.stringify({ error: 'Missing required fields: userId, title, body' }),
        { 
          status: 400, 
          headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
        }
      )
    }

    // Get user's device tokens from the database
    const { data: userTokens, error: tokenError } = await supabaseClient
      .from('user_device_tokens')
      .select('device_token')
      .eq('user_id', userId)

    if (tokenError) {
      console.error('Error fetching device tokens:', tokenError)
      return new Response(
        JSON.stringify({ error: 'Failed to fetch device tokens' }),
        { 
          status: 500, 
          headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
        }
      )
    }

    if (!userTokens || userTokens.length === 0) {
      return new Response(
        JSON.stringify({ message: 'No device tokens found for user' }),
        { 
          status: 200, 
          headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
        }
      )
    }

    // Send push notification to each device token
    const results = await Promise.allSettled(
      userTokens.map(async ({ device_token }) => {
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

    // Count successful and failed notifications
    const successful = results.filter(result => result.status === 'fulfilled').length
    const failed = results.filter(result => result.status === 'rejected').length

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
    console.error('Error sending push notification:', error)
    return new Response(
      JSON.stringify({ error: 'Internal server error' }),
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

  // Construct the notification payload
  const notificationPayload = {
    aps: {
      alert: {
        title,
        body
      },
      badge: badge || 1,
      sound: 'default',
      category: type ? `${type.toUpperCase()}_CATEGORY` : 'DEFAULT'
    },
    ...data
  }

  // Check if APNs configuration is available
  const apnsKeyId = Deno.env.get('APNS_KEY_ID')
  const apnsTeamId = Deno.env.get('APNS_TEAM_ID')
  const apnsPrivateKey = Deno.env.get('APNS_PRIVATE_KEY')
  const apnsBundleId = Deno.env.get('APNS_BUNDLE_ID')

  if (apnsKeyId && apnsTeamId && apnsPrivateKey && apnsBundleId) {
    // Use APNs for production
    return await sendViaAPNs(deviceToken, notificationPayload)
  } else {
    // For development/testing, just log the notification
    console.log('Sending push notification (development mode):', {
      deviceToken,
      payload: notificationPayload
    })
    return { success: true, mode: 'development' }
  }
}

async function sendViaAPNs(deviceToken: string, payload: any) {
  try {
    // This is a simplified APNs implementation
    // In production, you should use a proper APNs library
    
    const apnsUrl = Deno.env.get('APNS_URL') || 'https://api.push.apple.com'
    const apnsKeyId = Deno.env.get('APNS_KEY_ID')!
    const apnsTeamId = Deno.env.get('APNS_TEAM_ID')!
    const apnsPrivateKey = Deno.env.get('APNS_PRIVATE_KEY')!
    const apnsBundleId = Deno.env.get('APNS_BUNDLE_ID')!

    // Create JWT token for APNs authentication
    const jwt = await createAPNsJWT(apnsKeyId, apnsTeamId, apnsPrivateKey)
    
    const response = await fetch(`${apnsUrl}/3/device/${deviceToken}`, {
      method: 'POST',
      headers: {
        'Authorization': `bearer ${jwt}`,
        'apns-topic': apnsBundleId,
        'apns-push-type': 'alert',
        'Content-Type': 'application/json'
      },
      body: JSON.stringify(payload)
    })

    if (response.ok) {
      return { success: true, mode: 'apns' }
    } else {
      const errorText = await response.text()
      console.error('APNs error:', response.status, errorText)
      return { success: false, error: errorText }
    }
  } catch (error) {
    console.error('APNs send error:', error)
    return { success: false, error: error.message }
  }
}

async function createAPNsJWT(keyId: string, teamId: string, privateKey: string): Promise<string> {
  // This is a simplified JWT creation
  // In production, use a proper JWT library
  
  const header = {
    alg: 'ES256',
    kid: keyId
  }
  
  const payload = {
    iss: teamId,
    iat: Math.floor(Date.now() / 1000)
  }
  
  // For now, return a placeholder JWT
  // You'll need to implement proper JWT signing with the private key
  return 'placeholder-jwt-token'
} 