# Performance Review - HomeView avatar carousel

## 1) Scope & Budgets

- Flows/Functions to measure:
  - `HomeViewCacheManager.getFollowingUsers()`
  - `HomeViewCacheManager.loadAndSortFollowingUsers(forceRefresh:)`
  - `HomeViewCacheManager.filterProfilesForCarousel(_:)`
  - `HomeViewCacheManager.hasEverTracked(userId:)`
  - Secondary: `RelationshipService.fetchFollowing`, `ProfileService.fetchCurrentUserProfileAsync`, `ListeningHistoryService.getRecentActivityForUsers`

- Performance goals/budgets:
  - Warm avatar load (cached path): <= 120 ms
  - Cold avatar load (fresh path): <= 500 ms (N<=50 users)
  - Per-user gating (hasEverTracked): amortized <= 5 ms/user, total <= 200 ms

## 2) Measurement Protocol (temporary prints)

- Baseline BEFORE changes; then AFTER with the new granular logs below.
- Warm runs: median of 5. Cold runs: 3.
- We added DEBUG prints around each sub-step:

Examples now emitted under DEBUG:
```
PERF Cache.getFollowingUsers (cached path): <ms> ms (count=<n>)
PERF Cache.getFollowingUsers (cold path): <ms> ms (count=<n>)
PERF Cache.following_fetch: <ms> ms (count=<n>)
PERF Cache.current_profile_fetch: <ms> ms
PERF Cache.recent_activity_fetch: <ms> ms (users=<n>, activities=<n>)
PERF Cache.sort_profiles: <ms> ms (count=<n>)
PERF Cache.carousel_filter: <ms> ms (input=<n>, output=<n>)
PERF Cache.filterProfilesForCarousel total: <ms> ms (hasEverTracked=<ms> ms, in=<n>, out=<n>)
PERF Cache.loadAndSortFollowingUsers total: <ms> ms (final=<n>)
```

Please run HomeView and share the new logs to identify the slowest segment.

## 3) Constraints & Reuse

- Minimal edits, localized, reuse services and cache manager.
- Only DEBUG prints added so far.

## 4) Checks

- Move heavy work off main thread where safe (done for cache loads; VM work pending deeper breakdown).
- Avoid duplicate network calls (dedupe guards added for feed; avatars path analysis in progress).
- Prevent excessive SwiftUI re-renders; eliminate state changes during view render.

## 5) Findings/Hypotheses (based on current logs + code)

- Repeated warning: "Modifying state during view update" indicates state mutations are happening while SwiftUI is rendering. Likely sources:
  - `HomeView.getViewModel()` sets `@State var viewModel` during body render when first accessed.
  - `HomeViewCacheManager` publishes updates that may align with current render pass.
  - Multiple `.onReceive` may trigger synchronous state updates during rendering.

- Avatar carousel likely bottleneck: `filterProfilesForCarousel(_:)` calls `hasEverTracked(userId:)` which, when not cached, performs one DB call per user sequentially. For N users, this can be high latency.

## 6) Action Options (choose one; minimal-first)

1) Minimal change (parallelize checks with cap):
   - In `filterProfilesForCarousel`, query `hasEverTracked(userId:)` for multiple users concurrently with a small concurrency limit (e.g., 6-8), preserving existing cache TTL and behavior.
   - Expected improvement: significant reduction of wall-clock time for cold path without backend changes.

2) Better change (batch query):
   - Add a single batched DB call to fetch counts for all `userIds` via `IN (...)`, then compute `hasEverTracked` from that result. Avoids N network round-trips entirely.
   - Expected improvement: largest reduction, stable latency.

3) Warning fix (UI safety):
   - Initialize `viewModel` outside of view body (e.g., `.task` or `.onAppear` and avoid calling setter during render) and ensure published updates inside `onReceive`/`onChange` are deferred to next tick where necessary (MainActor `Task {}` or `DispatchQueue.main.async`).

## 7) Decision Gate

- Please select one of the options above (1 minimal, 2 best, 3 warning-only), and I will implement with minimal code changes.

## 8) Next Steps (after your selection)

- Implement chosen option.
- Re-run timings: 5 warm, 3 cold; attach logs and confirm against budgets.


