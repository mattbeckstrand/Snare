## Use Me Later — Simple path to great recommendations without SQL in-app

This note captures an incremental path to move recommendations behind a single API so the iOS app never ships raw SQL. Start simple, then swap the backend logic for an advanced model later without touching `MusicReelsViewModel` or `MusicReelsView.swift`.

### Goals
- Keep iOS dead-simple: call one endpoint, get a ranked list of `Song` rows.
- No SQL in the app. No migrations in the app release cycle.
- Easy to upgrade backend logic from heuristics → collaborative filtering → embeddings/ML.
- Guard rollout with a single feature flag.

### High-level architecture
- iOS calls: `GET /v1/recommendations` (or a Supabase Edge Function `recommendations`).
- The endpoint returns: an ordered list of songs with display fields needed by `MusicReelsView`.
- The endpoint decides where results come from:
  1) If precomputed table `similar_user_recs` is available → serve from there.
  2) Else use a simple heuristic (e.g., same-artist, friends/following, or global trending) — all server-side.
  3) Later: call an external ML service (vector/CF). Contract stays the same.

### Stable response contract (don’t change later)
```json
{
  "user_id": "uuid",
  "generated_at": "2025-01-01T12:00:00Z",
  "items": [
    {
      "rank": 1,
      "score": 0.83,
      "song": {
        "id": "uuid",
        "title": "...",
        "artist": "...",
        "album": "...",
        "album_art_url": "https://...",
        "spotify_id": "...",
        "apple_music_id": "...",
        "isrc": "...",
        "release_date": "2024-01-01"
      }
    }
  ]
}
```

### iOS integration sketch
- Add one function in `MusicReelsViewModel.loadRecommendations()` that hits the endpoint and maps `items[].song` → `Song`.
- Gate with one feature flag (in `Config/PerformanceFeatures.swift` or your flag holder) like `RECOMMENDATIONS_V1_ENABLED`.

Pseudo:
```swift
if FeatureFlags.RECOMMENDATIONS_V1_ENABLED {
  let res = try await recommendationsAPI.fetch()
  self.recommendations = res.items.map { mapToSong($0.song) }
} else {
  // existing path
}
```

### RPC contract for similar-taste (no reserved keywords)
Use `rec_limit` instead of `limit` to avoid SQL parsing errors.

Signature:
`get_similar_taste_recs(uid uuid, lookback_days int, rec_limit int)`

The iOS client already calls this shape.

### Minimal backend: Supabase Edge Function (TypeScript)
Place a function `recommendations` in `supabase/functions/recommendations/index.ts` that:
- Authenticates the user (reads JWT from `Authorization` header).
- Tries to read precomputed rows from `similar_user_recs` joined to `songs`.
- If empty, falls back to a simple heuristic (e.g., recent artists the user likes, unseen songs) using PostgREST selects — no raw SQL in iOS.

Example (trimmed):
```ts
// supabase/functions/recommendations/index.ts
import { serve } from "https://deno.land/std@0.208.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

serve(async (req) => {
  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const supabase = createClient(url, anon, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });

  const { data: user } = await supabase.auth.getUser();
  if (!user?.user) return new Response("Unauthorized", { status: 401 });
  const uid = user.user.id;

  // Try precomputed recs
  const { data: recs, error: recsErr } = await supabase
    .from("similar_user_recs")
    .select(
      `rank, score, song:songs!inner(id, title, artist, album, album_art_url, spotify_id, apple_music_id, isrc, release_date)`
    )
    .eq("user_id", uid)
    .order("rank")
    .limit(100);

  if (!recsErr && recs && recs.length > 0) {
    return new Response(JSON.stringify({ user_id: uid, generated_at: new Date().toISOString(), items: recs }), { headers: { "Content-Type": "application/json" } });
  }

  // Fallback heuristic: unseen recent songs by artists the user listened to recently
  // 1) recent artists for user
  const { data: myRecent } = await supabase
    .from("listening_history_with_song") // view that exposes (user_id, song_id, artist, played_at)
    .select("artist")
    .eq("user_id", uid)
    .gte("played_at", new Date(Date.now() - 1000*60*60*24*60).toISOString());

  const artists = [...new Set((myRecent ?? []).map(r => r.artist))];
  if (artists.length === 0) return new Response(JSON.stringify({ user_id: uid, generated_at: new Date().toISOString(), items: [] }), { headers: { "Content-Type": "application/json" } });

  // 2) candidate songs by those artists the user hasn't played
  const { data: candidates } = await supabase
    .from("songs")
    .select("id, title, artist, album, album_art_url, spotify_id, apple_music_id, isrc, release_date")
    .in("artist", artists)
    .limit(200);

  // In a real fallback, filter out already-played songs and sort by global recency/popularity
  const items = (candidates ?? []).slice(0, 100).map((s, idx) => ({ rank: idx + 1, score: 0.0, song: s }));
  return new Response(JSON.stringify({ user_id: uid, generated_at: new Date().toISOString(), items }), { headers: { "Content-Type": "application/json" } });
});
```

Notes:
- Keep one Postgres view like `listening_history_with_song` for the fallback to avoid raw SQL in the function body. You can later remove even that if you rely solely on `similar_user_recs`.
- Store secrets in function env; the iOS client never embeds SQL.

### Path to an “amazing” model later (no app change)
Behind the same endpoint, replace the source of truth:
1) Nightly Python job writes `similar_user_recs` (cosine on plays). Endpoint simply reads.
2) Real-time service (FastAPI/Cloud Run) scoring on request. The Edge Function proxies the call and formats response.
3) Embedding-based nearest neighbors (FAISS/PGVector). The Edge Function queries that service or materialized table.

Because the response contract stays stable, `MusicReelsView` and `MusicReelsViewModel` do not change.

### Feature flagging
- Add a single flag like `RECOMMENDATIONS_V1_ENABLED` (enum/const object, UPPERCASE_WITH_UNDERSCORE) and check it in exactly one place in the ViewModel to switch sources.

### Operational checklist
- Endpoint latency budget: < 250ms p50 from Supabase Edge → keep logic simple.
- Add basic metrics (count, latency, errors) and a kill-switch flag.
- Cache-control: short TTL (e.g., 1–5 min) if you front this with a CDN route.

### Why this gets rid of SQL (where it matters)
- The iOS app never sends SQL. It only calls one API.
- The Edge Function uses PostgREST selections (and optionally a view) or a precomputed table — you may still use SQL server-side, but that’s out of the app and can evolve independently.

### Minimal migration to start
1) Create the Edge Function `recommendations` reading `similar_user_recs` (already safe).
2) In `MusicReelsViewModel.loadRecommendations()`, if the flag is on, call the function and map.
3) Later, wire in the nightly job or ML service to populate better results — no iOS changes.


### What to remove when you fully cut over
- Remove the client-side aggregator function that currently produces recommendations:
  - File: `Snare/Services/MusicRecommendationService.swift`
  - Function: `MusicRecommendationService.getRecommendations(limit:)`
- Also safe to delete its internal strategy helpers once unused (optional):
  - `getPlatformRecommendations(limit:)`
  - `getFriendsAffinityRecommendations(limit:)`
  - `getDiscoverWeeklyStyleRecommendations(limit:)`
  - `getGenreExplorationRecommendations(limit:)`
  - `getFallbackRecommendations(limit:)`

Update the call site to stop using the service entirely:
- File: `Snare/ViewModels/MusicReelsViewModel.swift`
- Replace the calls to `recommendationService.getRecommendations(...)` inside `fetchRecommendations()` with a single network call to your API (Edge Function) or the Supabase RPC (`SupabaseService.fetchSimilarTasteRecommendations(...)`).


