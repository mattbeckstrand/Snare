// supabase/functions/spotify-token/index.ts
import { serve } from "https://deno.land/std@0.168.0/http/server.ts"

/* — small CORS helper — */
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
}

/* — generic JSON response helper — */
const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  })

/* — main handler — */
serve(async (req) => {
  // CORS pre-flight
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors })

  try {
    const body = await req.json()
    const { grant_type } = body

    /* — pull the secret values from Supabase env vars — */
    const clientId = Deno.env.get("SPOTIFY_CLIENT_ID")
    const clientSecret = Deno.env.get("SPOTIFY_CLIENT_SECRET")
    if (!clientId || !clientSecret) {
      return json({ error: "Server missing Spotify credentials" }, 500)
    }

    /* — build request to Spotify — */
    const form = new URLSearchParams({
      grant_type,
      ...(grant_type === "authorization_code" && {
        code: body.code,
        redirect_uri: body.redirect_uri,
      }),
      ...(grant_type === "refresh_token" && {
        refresh_token: body.refresh_token,
      }),
    })

    const res = await fetch("https://accounts.spotify.com/api/token", {
      method: "POST",
      headers: {
        Authorization: "Basic " + btoa(`${clientId}:${clientSecret}`),
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: form,
    })

    const data = await res.json()
    return json(data, res.status)
  } catch (e) {
    return json({ error: e.message }, 500)
  }
})