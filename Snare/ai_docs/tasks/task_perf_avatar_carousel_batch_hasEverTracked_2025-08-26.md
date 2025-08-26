# AI Task Planning Template - Starter Framework

> About This Template: This is a systematic framework for planning and executing technical projects with AI assistance. Use this structure to break down complex features, improvements, or fixes into manageable, trackable tasks that AI agents can execute effectively.

---

## 1. Task Overview

### Task Title
**Title:** [Perf] Avatar carousel cold-path optimization (batch hasEverTracked + render-safety)

### Goal Statement
**Goal:** Reduce HomeView avatar carousel cold-load from 10–12s to < 700 ms by replacing per-user `hasEverTracked` calls with a single batched query, with a small concurrency-capped fallback. Also eliminate repeated "Modifying state during view update" warnings by deferring state mutation during render. Keep edits minimal and localized.

---

## 2. Project Analysis & Current State

### Technology & Architecture
- **Frameworks & Versions:** Swift, SwiftUI, Combine
- **Language:** Swift
- **Database & API:** Supabase (PostgREST + Functions)
- **UI & Styling:** SwiftUI
- **Authentication:** Supabase Auth via `AuthService`
- **Key Architectural Patterns:** ViewModel (`@MainActor`) + Services + Cache Manager

### Current State
- Avatar carousel built from `HomeViewCacheManager.getFollowingUsers()` → `loadAndSortFollowingUsers()` → `filterProfilesForCarousel(_:)`.
- `filterProfilesForCarousel(_:)` calls `hasEverTracked(userId:)` sequentially, which may hit DB per user when cold → O(N) round-trips.
- Logs show cold path dominated by `hasEverTracked`: 4.5–10.3s for ~90 users.
- Repeated warnings: "Modifying state during view update" likely from mutating `@State` (`getViewModel()`) during body render.

---

## 3. Context & Problem Definition

### Problem Statement
Cold-path avatar load is dominated by per-user checks for listening-history existence. Sequential network calls create multi-second latency. Concurrent UI warnings indicate unsafe state mutation during render.

### Success Criteria
- [ ] Cold avatar load (N≈90): < 700 ms median (3 cold runs)
- [ ] Warm avatar load (cached path): < 120 ms median (5 warm runs)
- [ ] Remove all "Modifying state during view update" warnings on HomeView load
- [ ] No UI regressions; same filtering/ordering semantics

---

## 4. Development Mode Context

### Development Mode Context
- **🚨 Project Stage:** Active development
- **Breaking Changes:** Avoid; localized edits
- **Data Handling:** No schema changes required (prefer query-only changes)
- **User Base:** All users of Home feed
- **Priority:** Speed and stability with minimal edits

---

## 5. Technical Requirements

### Functional Requirements
- Keep current avatar visibility rules: current user included, honor privacy, include only users who have ever tracked.
- Preserve ordering logic (`sortProfilesByPriority`).

### Non-Functional Requirements
- **Performance:** Meet budgets above.
- **Usability:** No visible regressions.
- **Observability:** Add DEBUG timings for the new batched call.

### Technical Constraints
- Reuse `HomeViewCacheManager`, `SupabaseService`; keep logic local to `Services/`.
- No API schema changes; if a PostgREST filter is insufficient, add a small helper in `SupabaseService` that performs one `IN` query.

---

## 6. Data & Database Changes

### Database Schema Changes
- None.

### Data Model Updates
- None (use existing `Profile`/`ListeningHistory`).

### Data Migration Plan
- N/A.

---

## 7. API & Backend Changes

### Data Access Pattern Rules
- Prefer a single `IN (...)` batched query to derive "has any listening history" for all userIds at once.

### Server Actions
- N/A.

### Database Queries
- Add `SupabaseService` helper (read-only):
  - `getListeningHistoryAnyTracked(userIds: [UUID]) -> Set<String>` returning userIds with count > 0 (distinct by `user_id`).
  - Implementation: `from("listening_history").select("user_id").in("user_id", values: userIds).limit(1, foreignTable: nil, head: false)` with grouping/distinct or fetch and Set-ify client-side.

---

## 8. Frontend Changes

### New Components
- None.

### Page Updates
- `Snare/Views/Home/HomeView.swift`
  - Defer `@State` mutation in `getViewModel()` (dispatch to next tick) to avoid render-time state updates.

### State Management
- `Snare/Services/HomeViewCacheManager.swift`
  - Replace sequential `hasEverTracked(userId:)` loop with batched fetch via `SupabaseService` and one pass membership check.
  - Keep current TTL cache; only the source changes (batch result used to fill cache entries).

---

## 9. Implementation Plan

1) Add batched helper in `SupabaseService`:
   - `func getUsersWhoHaveTracked(userIds: [UUID]) async throws -> Set<String>`
   - Query `listening_history` with `IN` filter; return Set of lowercased `user_id` strings.
   - DEBUG timing print: `PERF Supabase.batched_hasEverTracked`.

2) Update `HomeViewCacheManager.filterProfilesForCarousel(_:)`:
   - Early exit and respect current-user, privacy checks.
   - Compute candidate UUIDs; call batched helper once.
   - Filter in-memory with Set membership. Maintain `ensureCurrentUserFirst`.
   - Populate `hasEverTrackedCache` entries based on batch result (value + timestamp) to preserve TTL behavior.
   - DEBUG prints remain (total time, in/out counts); remove per-user waits.

3) Safety fallback (minimal concurrency cap):
   - If batch call fails, fall back to existing per-user path but in parallel with a small concurrency limit (e.g., 8) using `withTaskGroup` and a semaphore.

4) Eliminate render-time state mutation warnings:
   - In `HomeView.getViewModel()`, wrap the assignment `self.viewModel = vm` in `DispatchQueue.main.async { ... }` when called from within view body during first render; or initialize `viewModel` in `.onAppear` before first `body` uses it.

5) Measurement:
   - Add/keep DEBUG prints for: `Supabase.batched_hasEverTracked`, `Cache.filterProfilesForCarousel total`, `Cache.getFollowingUsers (cold/warm)`, `Cache.loadAndSortFollowingUsers total`.
   - Run 3 cold + 5 warm; record medians.

---

## 10. Task Completion Tracking
- Attach before/after logs; confirm budgets met.
- Verify no UI warnings present after fix.

---

## 11. File Structure & Organization
- Modify:
  - `Snare/Services/HomeViewCacheManager.swift`
  - `Snare/Services/SupabaseService.swift` (new read helper)
  - `Snare/Views/Home/HomeView.swift`

---

## 12. AI Agent Instructions

### Implementation Workflow
- Minimal, localized edits. Prefer single batched query; add concurrency-capped fallback. Keep logs under DEBUG only.

### Communication Preferences
- Concise updates with measured improvements and files touched.

### Code Quality Standards
- Clear naming, early returns, main-only publishing, shallow nesting.

---

## 13. Second-Order Impact Analysis

### Impact Assessment
- Reduced DB chatter improves overall app responsiveness.
- Ensure privacy and inclusion rules unchanged.
- Verify that batching respects current user's presence even with invalid/missing UUIDs.

---

**Ready for approval**: After approval, proceed to implement the batched helper, update the filter with Set membership, add the fallback, and fix the render-time warning. Then capture before/after timings.


