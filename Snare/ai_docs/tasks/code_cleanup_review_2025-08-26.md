# Code Cleanup Review - Snare

> Use when duplication, dead code, commented blocks, or inconsistent style is observed.

---

## 1) Targets

**Files/areas:**
- Services: `SupabaseService.swift`, `DiscoveryCommentService.swift`, `ScenarioService.swift`, `FriendsService.swift`
- Views: `CommentDetailView.swift`, `HomeView.swift`, `UserProfileView.swift`, `UnifiedReviewView.swift`
- ViewModels: `DiscoverViewModel.swift`
- Utils: `UsernameValidator.swift`

**Problems observed:**
- Broad/empty catches swallowing errors (risk of silent failures)
- Heavy use of `try?` with ignored results
- Multiple `fatalError(...)` in production paths (crash risk)
- Large volume of debug `print(...)` statements in Services (noisy logs)
- Commented-out code blocks in a few Views
- TODO placeholders left in production code

---

## 2) Safety & Escalation Policy

- [ ] Perform a repository-wide reference scan BEFORE deleting or moving code
  - List symbol/file names to check: `sendMentionNotifications`, `sendCommentNotification`, `fetchFriendsListeningActivityAsync`, `FriendsService.fetchPeopleToFollow*`, `SupabaseService.fetchSongsByIds`
  - Use Xcode “Find in Workspace” and/or CLI search:
    ```bash
    # Replace <SymbolOrFile> as needed
    rg -n --hidden --glob '!node_modules' '<SymbolOrFile>' /Users/mattbeckatrand/Desktop/Snare/Snare
    ```

- [ ] If the code is a shared/public API or used across multiple layers, prefer deprecation first
  - Consider `@available(*, deprecated, message: "Use <Replacement>")` (Swift) and add DEBUG-only prints like `print("DEPRECATION: <symbol> used")`
  - Provide a minimal adapter/shim to avoid breaking call sites during transition

- [ ] Escalation triggers (notify the user before proceeding)
  - Touches core `Services/` interfaces or widely used `ViewModels/`
  - Requires architectural changes or affects > 15 files
  - Breaks public models or app-wide naming/paths

---

## 3) Verification Steps (Pre/Post Cleanup)

- [ ] Build clean with logs (CLI or Xcode)
- [ ] Run affected flows end-to-end and verify no runtime errors
- [ ] Add temporary DEBUG-only prints in risky paths to confirm no unexpected usage
- [ ] Remove/guard temporary prints before release

---

## 4) Staged Deletion/Normalization Plan

- Stage 1: Add minimal error handling where `catch {}` or `try?` hides failures; gate noisy prints behind `#if DEBUG`
- Stage 2: Replace remaining call sites or guard with user-visible fallback paths
- Stage 3: Remove obsolete commented-out blocks and stale TODO placeholders

---

## 5) Cleanup Actions

- [ ] Replace empty `catch {}` with scoped handling or debug print
- [ ] Replace `try?` where result matters; otherwise, comment why the failure is ignorable
- [ ] Wrap noisy `print` calls in Services with `#if DEBUG`
- [ ] Convert `fatalError` in configuration paths to user-facing errors where feasible
- [ ] Remove commented-out code blocks
- [ ] Resolve/convert TODO placeholders

---

## 6) Findings (with citations)

- Broad/empty catches observed:
  ```318:334:Snare/Views/Components/CommentDetailView.swift
  do { let songs = try await MusicServiceManager.shared.search(query: query) ... } catch {
  }
  ```
  ```621:675:Snare/Views/Components/CommentDetailView.swift
  do { ... } catch {}
  ```
  ```340:347:Snare/Views/Components/DiscoveryDetailView.swift
  do { let albums = try await MusicServiceManager.shared.searchAlbums(query: query) ... } catch { }
  ```

- `try?` prevalence (silent failure risk):
  ```72:93:Snare/Services/HomeViewCacheManager.swift
  try? await Task.sleep(...)
  ```
  ```95:135:Snare/Views/Components/UnifiedReviewView.swift
  spotifyTracks = (try? await SpotifyService.shared.getAlbumTracks(...)) ?? []
  ```
  ```179:205:Snare/Services/SupabaseService.swift
  request.httpBody = try? JSONSerialization.data(withJSONObject: body)
  ```

- `fatalError` in initializers/config:
  ```93:101:Snare/Services/SupabaseService.swift
  guard let supabaseUrl = URL(string: supabaseUrlString) else { fatalError("Supabase configuration missing") }
  if !AppConfig.shared.isConfigurationValid { fatalError("Supabase configuration invalid: ...") }
  ```
  ```10:13:Snare/Services/DiscoveryCommentService.swift
  guard let supabaseUrl = URL(string: AppConfig.shared.supabaseUrl) else { fatalError("Supabase URL is invalid") }
  ```

- Heavy prints in Services (prefer DEBUG-only):
  ```35:141:Snare/Services/ScenarioService.swift
  print("[ScenarioService] Fetching today's scenario...") ... many prints across file
  ```

- Commented-out code blocks:
  ```434:436:Snare/Views/Home/HomeView.swift
  // guard let (reviewId, profile) = reviewInfo else { return }
  // if let review = await viewModel.fetchReview(byId: reviewId) {
  ```

- TODOs left in production:
  ```705:706:Snare/ViewModels/DiscoverViewModel.swift
  // TODO: Replace with actual ratings when available
  ```

---

## 7) Proposed Minimal Edits (aligned with preferences)

- Error handling: add lightweight prints only where errors are currently swallowed and affect UX; otherwise add a one-line comment justifying the swallow.
- Logging: wrap service-layer prints with `#if DEBUG` to keep them in dev builds.
- Configuration crashes: replace `fatalError` with thrown errors surfaced to the UI during app startup, where possible; in deeply-initialization code paths, keep `fatalError` but add clearer messages and remediation hints.
- Remove obvious commented-out blocks and resolve TODO stubs that leak to UI logic.

---

## 8) Suggested Follow-up Tasks

- [ ] Gate ScenarioService prints with `#if DEBUG` and keep key user-facing prints
- [ ] Replace empty catches in `CommentDetailView` with debug prints or inline comments
- [ ] Convert `SupabaseService` fatalError -> surfaced startup error where feasible
- [ ] Remove commented-out code in `HomeView` and `UnifiedReviewView`
- [ ] Replace TODO placeholders in `DiscoverViewModel`

---

## 9) Residual debt

- Some `try?` usages are intentional for best-effort prefetching; document rationale inline.
- Startup configuration handling could be centralized later; out-of-scope for minimal pass.
