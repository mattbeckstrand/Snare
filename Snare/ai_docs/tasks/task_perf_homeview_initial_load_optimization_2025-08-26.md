# AI Task Planning Template - Starter Framework

> About This Template: This is a systematic framework for planning and executing technical projects with AI assistance. Use this structure to break down complex features, improvements, or fixes into manageable, trackable tasks that AI agents can execute effectively.

---

## 1. Task Overview

### Task Title
**Title:** [Perf] HomeView initial load optimization (off-main fetch + dedupe loads)

### Goal Statement
**Goal:** Reduce HomeView first-load time and eliminate state-update warnings by moving heavy work off the main actor and preventing duplicate initial loads. Target a responsive first paint that meets budgets while keeping edits minimal and reusing existing services.

---

## Changelog (Performance)

- Avatar prefetcher for top 8 users with stable per-user cache keys (`avatar:user:<id>`), limited concurrency (5), cancel on disappear.
- Kingfisher cache tuning: 60MB memory, 300MB disk, 30d expiration, max 6 conns/host.
- Stable avatar cache key write-through on success; preserves URL key for compatibility.
- Artwork loader: dual-cache write (URL + canonical album/song key) and throttled iTunes lookups (1s debounce per term/entity).
- Instrumentation logs: cache manager timings, avatar carousel draw window, first feed image draw, downloader in-flight count and avg payload.
- Feature flags in `PerformanceFeatures`: avatar prefetch, stable keys, dual artwork keys, iTunes throttle.

## Metrics (Before/After) – Fill after testing

| Milestone | Before (P50/P90) | After (P50/P90) | Delta |
| --- | --- | --- | --- |
| First meaningful paint (header visible) |  |  |  |
| First 8 avatars drawn |  |  |  |
| First feed image drawn |  |  |  |
| In-flight requests @1s |  |  |  |

## Test Notes
- Warm and cold runs on mid-range device; Wi‑Fi and 4G.
- Verify ≤ 12 image requests on first screen; scroll jank ≤ 5/1000 frames.
- Verify avatar cache hit rate ≥ 80% on second visit for top 8.

---

## 2. Project Analysis & Current State

### Technology & Architecture
- **Frameworks & Versions:** Swift, SwiftUI, Combine
- **Language:** Swift
- **Database & ORM:** Supabase (PostgREST + Functions)
- **UI & Styling:** SwiftUI
- **Authentication:** Supabase Auth via `AuthService`
- **Key Architectural Patterns:** ViewModel (`@MainActor`) + Services + Cache Manager

### Current State
- Home feed is assembled via `HomeViewModel.fetchFollowingActivityOptimized()` and `HomeViewCacheManager.loadFollowingActivity()`.
- `HomeViewModel` is `@MainActor`, risking heavy work on main when fetching/processing.
- `HomeView` onAppear also preloads via `HomeViewCacheManager`, potentially causing duplicate initial loads.
- Logs (DEBUG):
  - `PERF HomeViewModel.checkAppleMusicAuth: 2.2 ms`
  - `PERF HomeViewCache.loadFollowingActivity: 1783.6 ms`
  - `PERF HomeViewModel.fetchFollowingActivity: 5215.8 ms`
  - `PERF HomeViewModel.loadCriticalDataFirst: 5216.4 ms`
  - `PERF HomeView.onAppear.preload: 9090.4 ms`
  - Repeated: `Modifying state during view update, this will cause undefined behavior.`

---

## 3. Context & Problem Definition

### Problem Statement
Initial Home load is multi‑second and emits repeated state-update warnings. Heavy network + feed processing likely run on the main actor, and duplicate initial loads between the VM and Cache Manager inflate total time and contention.

### Success Criteria
- [ ] Remove repeated "Modifying state during view update" warnings on Home load
- [ ] `HomeViewModel.fetchFollowingActivity` < 1000 ms (cold) and < 300 ms (warm)
- [ ] `HomeView.onAppear.preload` < 300 ms (warm) by eliminating duplicate work
- [ ] Functional parity preserved; reuse existing services/caches

---

## 4. Development Mode Context

### Development Mode Context
- **🚨 Project Stage:** Active development
- **Breaking Changes:** Avoid; minimal edits only
- **Data Handling:** No schema changes
- **User Base:** All users of Home feed
- **Priority:** Speed with minimal code changes

---

## 5. Technical Requirements

### Functional Requirements
- Fast initial feed render without duplicate initial loads.
- Heavy I/O and processing off-main; UI updates on main only.
- Keep timing prints under DEBUG only.

### Non-Functional Requirements
- **Performance:** Meet targets above.
- **Security:** No changes.
- **Usability:** No UI regressions.

### Technical Constraints
- Reuse `HomeViewCacheManager`, existing `Service` methods, and `PerformanceTracker`.
- Avoid refactors and cross-layer moves.

---

## 6. Data & Database Changes

### Database Schema Changes
- None

### Data Model Updates
- None

### Data Migration Plan
- N/A

---

## 7. API & Backend Changes

### Data Access Pattern Rules
- No backend changes.

### Server Actions
- N/A

### Database Queries
- Use existing services (`SupabaseService`, `ListeningHistoryService`, `DiscoveryService`, `RelationshipService`).

---

## 8. Frontend Changes

### New Components
- None

### Page Updates
- `Snare/Views/Home/HomeView.swift`
  - Ensure initial preload does not duplicate VM critical load (one-time gate).
  - Keep background preload but avoid concurrent duplicate fetches.

### State Management
- `Snare/ViewModels/HomeViewModel.swift`
  - In `fetchFollowingActivityOptimized()`: run network + processing off-main; publish results on main.
  - Add granular DEBUG prints for sub-steps (following, history, reviews, discoveries, reposts, processing).
  - Guard initial path to avoid dual triggers (`hasLoadedInitialData` + dedicated flag).
- `Snare/Services/HomeViewCacheManager.swift`
  - Ensure `loadFollowingActivity()` doesn’t re-enter; prefer cached fast-return.

---

## 9. Implementation Plan
- Add timing around sub-steps inside `fetchFollowingActivityOptimized()`.
- Offload heavy work:
  - Use `Task.detached(priority: .userInitiated)` for fetch + processing; avoid mutating `self` off-main.
  - Switch to main actor to set `@Published` and cache.
- Dedupe initial load:
  - Gate `HomeView.onAppear` preload vs `HomeViewModel.loadCriticalDataFirst()` so only one runs initially.
  - Prefer showing cached content instantly; VM refresh runs once in background.
- Ensure UI-safe updates:
  - Audit any state mutations during render; schedule on main after render if needed.
- Re-run timings (3 cold, 5 warm) and update perf notes.

---

## 10. Task Completion Tracking
- Attach before/after logs with medians and confirm budgets met.

---

## 11. File Structure & Organization
- Modify:
  - `Snare/Views/Home/HomeView.swift`
  - `Snare/ViewModels/HomeViewModel.swift`
  - `Snare/Services/HomeViewCacheManager.swift`

---

## 12. AI Agent Instructions

### Implementation Workflow
- Minimal, localized edits; no API/schema changes; add DEBUG prints only.

### Communication Preferences
- Concise updates with measured improvements (ms) and files touched.

### Code Quality Standards
- Clear naming, early returns, main-only publishing, shallow nesting.

---

## 13. Second-Order Impact Analysis

### Impact Assessment
- Risk of races when moving work off main—update on main only.
- Ensure no duplicate cache invalidations or notifications.
- Verify pagination still correct after batching updates.

---

**🎯 Ready to Plan Your Next Project?**

This template gives you the framework - now fill it out with your specific project details!

This template is part of ShipKit - AI-powered development workflows and templates  
Get the complete toolkit at: https://shipkit.ai
