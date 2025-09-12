## Reels next steps

A concise plan to ship a solid first version of the music recommender powering `MusicReelsView` next week. The app is already wired to read `user_recommendations` and log `reel_events` / `reels_ratings`.

### 1) Verify logging now
- **Reel events**: confirm `impression_start`, `impression_end`, and `added_to_library` rows appear while swiping.
- **Ratings**: confirm `reels_ratings` receives `thumbs_up` / `thumbs_down`.
- **Seen**: confirm `user_seen_songs` updates on playback start.

### 2) Define training data views
- **Interactions view**: join `reel_events` + `reels_ratings` + `listening_history` into per-(user_id, song_id, timestamp, weight) rows.
  - Suggested weights (tune later):
    - thumbs_up +4, add_to_library +5, preview completion +3
    - 40–80% watch +1
    - <2s quick-skip −3, thumbs_down −4
  - Apply recency decay: multiply by exp(−age_days/30).
- **Exclusions view**: `blocked_songs`, recent `user_seen_songs`, and same-artist caps.

### 3) Baseline model (week 1 target)
- **Algorithm**: implicit MF (ALS) or LightFM on the interactions matrix.
- **Procedure**:
  - Export interactions → train → compute top-N per user.
  - Optionally store user/item factors for diagnostics.
  - Evaluate offline (AUC/NDCG@K) on held-out impressions.
  - Write `user_recommendations(user_id, song_id, score, reason, generated_at)`.

### 4) Content/cold-start features
- Backfill `song_features` using provider audio features (Spotify) and text embeddings (title/artist/genre). Add audio embeddings later.
- Use content similarity to expand candidates for users with little history.

### 5) Serving path (already integrated in app)
- **Batch job**: nightly/hourly job fills `user_recommendations`.
- **Client**: `MusicRecommendationService` pulls `user_recommendations` first, then falls back to platform/friends/trending, filtering seen/listened.
- **Diversity**: enforce per-artist caps in generation (e.g., max 2 per 20).

### 6) Metrics to monitor
- **Offline**: AUC, NDCG@10/20, coverage/diversity.
- **Online**: preview completion rate, add-to-library, net likes, session length, quick-skip rate.

### 7) Security / RLS checks
- Ensure RLS on `user_recommendations`, `reel_events`, `reels_ratings`: users can only read/write their own rows.

### 8) Nice-to-have next
- **pgvector** retrieval with user/content embeddings; ANN index for fast recall.
- **Session-aware re-ranker** that boosts current-session topics.
- **Exploration**: sprinkle 5–10% long-tail candidates; calibrate via bandits.

### Minimal checklist
- [ ] Validate DB logging for events/ratings/seen.
- [ ] Create SQL views for interactions and exclusions.
- [ ] Train implicit MF baseline; export top-N per user.
- [ ] Populate `user_recommendations` on a schedule.
- [ ] Add diversity caps and exclusion filters in generation.
- [ ] Set up dashboards for online metrics.


