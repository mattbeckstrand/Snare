import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { corsHeaders } from '../_shared/cors.ts'

type RemoteConfig = {
  version: number
  ttlSeconds: number
  flags: Record<string, { enabled: boolean; rollout: number }>
  params: Record<string, number>
  minAppVersion?: string
  note?: string
}

const defaultConfig: RemoteConfig = {
  version: 1,
  ttlSeconds: 3600,
  flags: {
    NEW_RECOMMENDATIONS_V2: { enabled: true, rollout: 50 },
    DISABLE_MENTIONS: { enabled: false, rollout: 0 }
  },
  params: {
    "rec.reels.weight_artist_neighbors": 1.0,
    "rec.reels.weight_similar_taste": 0.85,
    "rec.reels.weight_friends_affinity": 0.7,
    "rec.reels.friend_repeat_bonus_per_extra": 0.1,
    "rec.reels.weight_platform": 0.45,
    "rec.discovery.platform_share": 0.5,
    "rec.genre.variety_offset": 5
  },
  minAppVersion: "1.1.0",
  note: "Initial remote config"
}

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  // In a real implementation, you could load from storage/db and optionally personalize
  // For now, return a static config with caching headers
  const body = JSON.stringify(defaultConfig)
  return new Response(body, {
    status: 200,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json',
      // Encourage client caching; client also uses ttlSeconds
      'Cache-Control': 'public, max-age=60, s-maxage=60'
    }
  })
})


