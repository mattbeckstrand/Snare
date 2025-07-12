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
      .eq('is_active', true)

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

  // For development, you'll need to use a service like:
  // - Apple Push Notification Service (APNs) directly
  // - Firebase Cloud Messaging (FCM)
  // - A third-party service like Pushwoosh, OneSignal, etc.

  // This is a placeholder implementation
  // You'll need to replace this with actual APNs or FCM implementation
  
  console.log('Sending push notification:', {
    deviceToken,
    payload: notificationPayload
  })

  // TODO: Implement actual push notification sending
  // Example with APNs:
  /*
  const apns = new APNS({
    keyId: Deno.env.get('APNS_KEY_ID'),
    teamId: Deno.env.get('APNS_TEAM_ID'),
    privateKey: Deno.env.get('APNS_PRIVATE_KEY'),
    bundleId: Deno.env.get('APNS_BUNDLE_ID')
  })

  return await apns.send({
    deviceToken,
    payload: notificationPayload
  })
  */

  // For now, just return success
  return { success: true }
} 