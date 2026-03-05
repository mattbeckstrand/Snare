# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Snare is a social music iOS app built with SwiftUI. Users track what they and people they follow are listening to, discover trending music, post reviews/discoveries, participate in daily music scenarios, and message each other. The backend is Supabase (PostgreSQL + Realtime + Edge Functions).

## Build & Run

```bash
# Open in Xcode
open Snare.xcodeproj

# Build (CLI)
xcodebuild -project Snare.xcodeproj -scheme Snare -sdk iphonesimulator build

# Run all tests
xcodebuild -project Snare.xcodeproj -scheme Snare -destination 'platform=iOS Simulator,name=iPhone 16' test

# Run a single test by name
xcodebuild -project Snare.xcodeproj -scheme Snare -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:SnareTests/SnareTests/userFavorite_hasMeaningfulContent_withTextOnly test

# Deploy edge function
supabase functions deploy <function-name> --project-ref $SUPABASE_PROJECT_ID

# Run refactor risk scan (checks protected files, force unwraps, large files)
./scripts/refactor_risk_scan.sh
```

Test targets: **SnareTests** (unit, Swift Testing framework with `@Test` macros), **SnareUITests** (UI automation). Deploy of `remote-config` edge function is automatic via GitHub Actions on push to `main`.

## Configuration & Secrets

- API keys (Supabase, Spotify, Apple Music, PostHog, OpenAI) live in `Snare/Info.plist` — **gitignored**, each developer has their own
- `LocalConfig.xcconfig` — gitignored, developer-specific build settings
- `Debug.xcconfig` and `Release.xcconfig` — checked in, shared build settings
- Supabase credentials are loaded at runtime via `AppConfig.swift` which reads from Info.plist
- Never hardcode or hallucinate API keys; always reference values from Info.plist / .env files

## Architecture

**Pattern**: MVVM with Combine for reactive state management.

**App lifecycle**: `SnareApp.swift` → `RootView.swift` (auth gate) → `ContentView.swift` (5-tab TabView: Home, Discover, Messages, Friends, Profile)

**Onboarding flow**: AuthView → ProfileCreationView → MusicPlatformConnectView → GenrePickerView → AlbumPickerView

### Key Layers

| Layer | Location | Purpose |
|-------|----------|---------|
| **Views** | `Snare/Views/` | SwiftUI views organized by feature (Home/, Discover/, Messages/, Scenarios/, Components/, etc.) |
| **ViewModels** | `Snare/ViewModels/` | ObservableObject classes with @Published properties. Major ones: `AuthViewModel`, `HomeViewModel`, `ProfileViewModel`, `MusicReelsViewModel`, `DiscoverViewModel` |
| **Models** | `Snare/Models/` | Codable structs (Profile, Song, Album, Artist, FeedItem, Discovery, DirectMessage, Scenario, etc.) |
| **Services** | `Snare/Services/` | Singleton services organized by domain subdirectory |
| **Utils** | `Snare/Utils/` | Extensions, helpers, analytics, theme, secure storage |
| **Config** | `Snare/Config/` | AppConfig (runtime config loader), FeatureFlags |

### Service Organization (`Snare/Services/`)

- `SupabaseService.swift` — Central database client (~3000 LOC), handles all Supabase queries with caching and chunked fetching
- `AuthAndConnections/` — Auth, platform connections (Spotify OAuth, Apple Music)
- `DataAndState/` — SharedDataManager (centralized in-memory state), CacheService, SyncManager, HomeViewCacheManager, ScenarioService
- `Music/` — MusicKit playback, Apple Music integration, Spotify integration
- `Social/` — Friends, relationships, comments, likes, reviews, discoveries, DMs
- `Notifications/` — Push notification registration and handling
- `ProfileAndMedia/` — Profile CRUD, artwork/avatar services
- `Navigation/` — DeepLinkService, NavigationCoordinator
- `SongProviders/` — ISRC lookup, unified song search across platforms
- `Supabase/` — Database-specific helpers and realtime subscriptions
- `AdminAndFeedback/` — Admin tools, feedback, content reporting

### State Management

- `SharedDataManager` holds centralized state: current user profile, following list, cached data
- `CacheService` provides multi-layer caching (in-memory + persistent)
- Services use `.shared` singleton pattern extensively
- Views receive state via `@EnvironmentObject` (AuthViewModel, NotificationService, StartupPerformanceManager)

### Backend (Supabase Edge Functions)

Located in `supabase/functions/`, written in Deno/TypeScript:
- `spotify-token` — OAuth token refresh
- `get-spotify-auth-status` — Auth status check
- `send-push-notification` — Push delivery
- `notify-scenario-results` — Scenario completion notifications
- `remote-config` — Feature flag management
- `create-report`, `create-comment-report` — Content reporting
- Shared CORS config in `supabase/functions/_shared/cors.ts`
- Function config in `supabase/config.toml`
- Database migrations in `supabase/migrations/`

## Key Dependencies

- **Supabase Swift SDK** — Database, auth, realtime
- **MusicKit** — Apple Music integration
- **Kingfisher** — Image loading and caching
- **PostHog** — Analytics and feature flags (initialized in AppDelegate)

All managed via Swift Package Manager through Xcode.

## Refactor Constraints

See `REFACTOR_CHARTER.md` for full details. Key rules:

**Protected Files — Do Not Edit:**
1. `Snare/Services/ProfileAndMedia/ArtworkService.swift`
2. `Snare/Services/ProfileAndMedia/ItunesArtworkService.swift`
3. `Snare/Services/ProfileAndMedia/ArtistArtworkService.swift`
4. `Snare/Services/Music/AppleMusic/AppleMusicDeduplicationService.swift`
5. `Snare/Services/DataAndState/ListeningHistoryService.swift`
6. `Snare/Services/Music/UnifiedSongService.swift`
7. `Snare/Services/SupabaseService.swift` — listening-history artwork normalization sections only

**Merge Gates:** Protected-file check passes → risk scan reviewed → tests pass → manual smoke checklist (`docs/refactor/smoke_checklist.md`) completed for touched flows.

**Scope Rules:** One subsystem per PR. Keep PRs small and reversible. Don't combine structural moves with logic changes. Bug fixes outside refactor scope go to separate PRs.

## Conventions

- Dark mode is the default and enforced theme
- Song fetch queries are chunked (max 10 per request) to avoid timeouts
- Performance: startup is optimized with `StartupPerformanceManager`, avatar prefetching (`AvatarPrefetcher`), and `HomeViewCacheManager` for feed caching
- Tests use Swift Testing framework (`import Testing`, `@Test` macro, `#expect(...)` assertions) — not XCTest
- **PostHog analytics:** consult existing naming conventions before creating new event/property names. Use enums/constants for names referenced in multiple places. Feature flags should be used in as few callsites as possible; gate on valid/expected values. Never hallucinate API keys.
