# Snare Codebase Health Assessment & Cleanup Roadmap

**Last updated:** 2026-03-02

## Context

After months away from the codebase, a comprehensive audit was performed across all 349 Swift files (~101,800 LOC). The codebase has grown organically with features stacking on features, leading to significant duplication, inconsistency, and maintainability debt. This document catalogs every major issue found and proposes a phased cleanup approach.

---

## Executive Summary

| Metric | Value | Health |
|--------|-------|--------|
| Total Swift files | 349 | - |
| Total lines of code | ~101,800 | - |
| Files over 1000 LOC | 17 | Bad |
| Singleton `.shared` references | 1,529 across 212 files | Concerning |
| `@Published` vars in ProfileViewModel | 46 | Bad |
| `@Published` vars in UserProfileViewModel | 26 | Bad (and duplicates ProfileVM) |
| Empty `catch {}` blocks | ~120 across 10+ files | ~~Bad~~ Improved |
| Silent `try?` failures | ~104 across 30+ files | Bad |
| Force-unwrapped URLs | 57 | ~~Bad~~ Improved |
| `fatalError()` in service init | 10 | ~~Bad~~ Fixed |
| Test files | 4 (21 tests total) | Very Bad |
| Test framework consistency | Mixed XCTest + Swift Testing | Bad |

---

## Phase Status

| Phase | Status | Date Completed |
|-------|--------|---------------|
| Phase 1: Critical Fixes | **DONE** | 2026-03-02 |
| Phase 2: Error Handling Overhaul | **DONE** | 2026-03-02 |
| Phase 3: Deduplication Sprint | **DONE** | 2026-03-02 |
| Phase 4: SupabaseService Decomposition | Pending | - |
| Phase 5: ViewModel Cleanup | Pending | - |
| Phase 6: View Layer Cleanup | Pending | - |
| Phase 7: Testing Foundation | Pending | - |

---

## Phase 1: Critical Fixes (Safety & Correctness) — DONE

- [x] Fix SecureStorage `deleteString` prefix bug — removed erroneous `"me.Snare."` prefix
- [x] Move PostHog API key from AppDelegate to Info.plist via `AppConfig.shared.postHogApiKey`
- [x] Remove double startup call — kept in `RootView.swift`, removed from `SnareApp.swift`
- [x] Remove dead code:
  - `handleDeepLinkNavigation()`, `pendingDeepLinkNavigation`, `messagesUnreadCount`, `showReviewLoadErrorAlertState()`, `showDiscoveryLoadErrorAlertState()`, `refreshMessagesUnreadBadge()` from ContentView
  - `printSummary()` from PerformanceTracker
  - `debugSize(_:)` from ViewExtensions and its 2 call sites
  - Empty `SongProviders/` directory
  - Dead `colorScheme` preference logic in SnareApp
- [x] Fix `String: Identifiable` anti-pattern — replaced with `IdentifiableString` wrapper struct

**Files touched:** SecureStorage.swift, AppConfig.swift, AppDelegate.swift, SnareApp.swift, RootView.swift, ViewExtensions.swift, ProfileView.swift, PopularThisWeekSection.swift, UserListensWrappedView.swift, ContentView.swift, PerformanceTracker.swift, NewReleasesSection.swift, NewReleaseGridView.swift

---

## Phase 2: Error Handling Overhaul — DONE

- [x] Replace 19 empty `catch {}` blocks with error logging across 9 files
- [x] Replace 10 `fatalError()` calls with `assertionFailure()` + graceful fallback in service inits
- [x] Replace 23 force-unwrapped URLs with safe `guard let url = URL(string:)` construction across 13 files

**Files touched:** HomeViewModel.swift, CommentDetailView.swift, FeedPlaylistCard.swift, FeedReviewCard.swift, PriorityFeedCard.swift, AlbumPickerView.swift, ArtistDetailView.swift, VerticalReviewCard.swift, CrossPlatformLinkService.swift, SupabaseService.swift, MentionService.swift, CommentLikeService.swift, RepostService.swift, DiscoveryCommentService.swift, CommentService.swift, ListeningStatsService.swift, NotificationService.swift, UnifiedReviewView.swift, SpotifyService+Pause.swift, SpotifyService.swift, SpotifyAuthService.swift, PushNotificationService.swift, DeepLinkService.swift, AdminService.swift, ReportService.swift, AuthService.swift, PlatformConnectionService.swift, ScenarioService.swift, ReviewShareSheet.swift, AuthView.swift

---

## Phase 3: Deduplication Sprint — DONE

- [x] **SupabaseService today/week pairs** — Deleted 3 dead "Today" fetch methods (~165 lines): `fetchMostListenedSongsToday()`, `fetchMostReviewedSongsToday()`, `fetchMostLikedReviewToday()`. The "ThisWeek" variants were the only ones actually called.
- [x] **SupabaseService Combine publishers** — Deleted 4 zero-caller Combine methods, converted `fetchMusicPlatforms()` from Combine to async/await, migrated caller in AuthViewModel (~80 lines)
- [x] **Report sheets → 1 generic** — Created `ReportSheet` with `ReportContentType` enum (review/discovery/comment/user), updated 12 call sites across 11 files, deleted 4 old files (~320 lines saved)
- [x] **OpenInProvider buttons → 1 generic** — Created `OpenInProviderButton` with `OpenInProviderContent` enum (song/album/artist), updated 7 call sites across 6 files, deleted 3 old files (~240 lines saved)
- [x] **FeedDiscoveryCard/CompactCard shared logic** — Extracted `DiscoverySocialViewModel` for shared social state (like/repost/comment), removed ~180 lines of duplicated logic from compact card
- [x] **Comment like operations** — Consolidated triple-duplicated like/unlike/hasLiked/getLikeCount from ReviewCommentService + DiscoveryCommentService into existing CommentLikeService (~100 lines removed)

**New files created:**
- `Snare/Views/Components/ReportSheet.swift`
- `Snare/Views/Components/OpenInProviderButton.swift`
- `Snare/ViewModels/DiscoverySocialViewModel.swift`

**Files deleted (7):**
- `ReportReviewSheet.swift`, `ReportDiscoverySheet.swift`, `ReportCommentSheet.swift`, `ReportUserSheet.swift`
- `OpenInProviderButtonView.swift`, `OpenInProviderAlbumButtonView.swift`, `OpenInProviderArtistButtonView.swift`

---

## Phase 4: SupabaseService Decomposition — PENDING

### Goal
Reduce `SupabaseService.swift` from ~3,040 LOC to under 500 LOC by extracting domain-specific methods into focused services.

### Plan
1. Extract domain-specific methods into focused services (continue the pattern started in `Snare/Services/Supabase/`)
2. Group by domain: trending, reviews, discoveries, profiles, listening history, scenarios
3. Target: SupabaseService.swift becomes a thin client with shared config only

### Current State of SupabaseService
- ~40 `fetch*` methods covering every domain
- 40 `.shared` self-references
- Partially decomposed: `Snare/Services/Supabase/` has 6 extension files already
- Remaining Combine publisher methods were removed in Phase 3

---

## Phase 5: ViewModel Cleanup — PENDING

### Plan
1. Decompose ProfileViewModel (46 @Published) into sub-ViewModels (profile, favorites, search, listening history, social)
2. Merge shared logic between ProfileViewModel and UserProfileViewModel into a shared protocol + base implementation
3. Standardize auth access pattern (choose one: EnvironmentObject OR .shared, not both)
4. Fix `@StateObject` with singletons → use `@ObservedObject` or direct access

### Key Files
- `Snare/ViewModels/ProfileViewModel.swift` (2,012 LOC, 46 @Published vars)
- `Snare/ViewModels/UserProfileViewModel.swift` (906 LOC, 26 @Published vars)

---

## Phase 6: View Layer Cleanup — PENDING

### Plan
1. Split `ViewExtensions.swift` into focused extension files
2. Break up the 12 views over 1000 LOC into smaller, composable sub-views
3. Consolidate card views where possible with shared layout components
4. Unify notification naming conventions (mixed PascalCase/camelCase in AppNotifications.swift)

### Large Views Needing Decomposition
| LOC | File | Core Problem |
|-----|------|-------------|
| 2,111 | `Views/Components/UnifiedReviewView.swift` | Massive view, should be split |
| 1,536 | `Views/Components/ReviewDetailView.swift` | Giant view |
| 1,532 | `Views/FriendsView.swift` | View doing too much |
| 1,414 | `Views/ProfileView.swift` | View doing too much |
| 1,365 | `Views/Components/ScenarioResultsView.swift` | Giant view |

---

## Phase 7: Testing Foundation — PENDING

### Plan
1. Standardize all tests on Swift Testing framework (`import Testing`, `@Test`, `#expect`)
2. Add unit tests for critical services (SupabaseService fetch methods, AuthService, ProfileService)
3. Add ViewModel tests (ProfileViewModel, HomeViewModel state transitions)
4. Target: every service and VM has at least one happy-path test

### Current State
- 4 test files, 21 total tests for ~101,800 LOC
- Mixed XCTest + Swift Testing frameworks
- Zero coverage on all ViewModels, services, navigation, error handling, and cache behavior

---

## Remaining Known Issues (Not Yet Addressed)

### Consistency
- **Notification names**: Mixed PascalCase (`CommentAdded`) and camelCase (`reviewCreated`) in AppNotifications.swift
- **Class declarations**: Inconsistent use of `final class` vs `class`
- **ObservableObject conformance**: Some services conform, similar ones don't
- **Auth access**: Split between `@EnvironmentObject var authViewModel` (21+ views) and `AuthService.shared.session` (41+ references)
- **`@StateObject` with singletons**: 30+ instances where `@ObservedObject` or direct `.shared` access would be more correct

### Feature Flags
- Two separate systems: `FeatureFlags.swift` (UserDefaults) and `PerformanceFeatures.swift` (RemoteConfigService)
- Free function `stablePercentileForUser` pollutes global namespace

### Silent Failures
- ~104 `try?` usages that silently swallow errors (partially addressed in Phase 2 but not all audited)
- Dead function `fetchFriendsListeningActivityAsync()` always returns `[]`

---

## Verification Plan
After each phase:
1. Build in Xcode to verify compilation
2. Run tests to verify existing tests still pass
3. Run `./scripts/refactor_risk_scan.sh` to check protected files and risk indicators
4. Follow `docs/refactor/smoke_checklist.md` for manual QA on touched flows
5. One subsystem per PR (per REFACTOR_CHARTER.md)

---

## Protected Files — Do Not Edit
1. `Snare/Services/ProfileAndMedia/ArtworkService.swift`
2. `Snare/Services/ProfileAndMedia/ItunesArtworkService.swift`
3. `Snare/Services/ProfileAndMedia/ArtistArtworkService.swift`
4. `Snare/Services/Music/AppleMusic/AppleMusicDeduplicationService.swift`
5. `Snare/Services/DataAndState/ListeningHistoryService.swift`
6. `Snare/Services/Music/UnifiedSongService.swift`
7. `Snare/Services/SupabaseService.swift` — listening-history artwork normalization sections only
