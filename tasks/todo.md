# Snare Refactor — Remaining Work (Phases 5d, 6, 7)

## Context

Phases 4 and 5a-5c are complete:
- **Phase 4**: SupabaseService decomposed from 2,660 → 378 LOC across 8 extension files. Build verified.
- **Phase 5a-5c**: ProfileViewModel decomposed from 2,012 → 1,261 LOC via 3 extension files (Search 122 LOC, Social 180 LOC, ListeningHistory 479 LOC). 16 private properties changed to internal. Build verified.
- **Phase 5e (auth standardization): DEFERRED** — 49 files with `@EnvironmentObject var authViewModel` + 107 `AuthService.shared.session` references. Massive blast radius violates charter's "one subsystem per PR" rule. Both patterns (environment injection in views, direct singleton in services) serve their respective layers correctly. No bugs reported from the mixed access. Revisit only if a concrete defect requires it.

---

## Step 1: Phase 5d — ProfileDataProviding Protocol ✅ DONE
- [x] Created `Snare/ViewModels/ProfileDataProviding.swift` with shared protocol
- [x] Updated `ProfileViewModel.swift` conformance → `ProfileDataProviding`
- [x] Updated `UserProfileViewModel.swift` conformance → `ProfileDataProviding`
- [ ] Verify build (user will build)

## Step 2: Phase 6a — ProfileView Decomposition ✅ DONE
- [x] Created `Snare/Views/ProfileComponents/` directory
- [x] Extracted `ProfileTabBar.swift` (tabBar, tabButton, repliesSearchBar, mainContent, navigate functions)
- [x] Extracted `ProfileContextButtons.swift` (contextButtons, reviewsContextButtons, listensContextButtons, playlistsContextButtons, repliesContextButtons, followersFollowingCounts, connectedPlatforms)
- [x] Extracted `ProfileHeaderButtons.swift` (notification bell + settings gear)
- [x] Extracted `ProfileHelpers.swift` (getConnectedPlatforms, platformLogo, rollingListensCount, reviewsCount, tabNumber, calculateTabNumber)
- [x] Trimmed `ProfileView.swift` from 1,405 → 866 LOC
- [x] Changed 15 `private` properties to `internal` for cross-file extension access
- [ ] Verify build (user will build)

## Step 3: Phase 6b — FriendsView Decomposition ✅ DONE
- [x] Created `Snare/Views/FriendsComponents/` directory
- [x] Extracted `SearchResultCard.swift` (~245 LOC) — standalone struct with follow/unfollow logic
- [x] Extracted `FollowingUserCard.swift` (~235 LOC) — standalone struct with unfollow/follow logic
- [x] Extracted `EnhancedPersonCardWithNavigation.swift` (~322 LOC) — standalone struct with full relationship/activity logic
- [x] Trimmed `FriendsView.swift` from 1,540 → 630 LOC
- [x] Preserved `preloadFriendsProfileImages()` as extension on FriendsView
- [ ] Verify build (user will build)

## Step 4: Phase 6c — ReviewDetailView Decomposition ⬜ TODO
- [x] Create `Snare/Views/Components/ReviewDetailComponents/` directory
- [x] Extract social helpers (loadSocialData, toggleLike, toggleRepost, loadLikeStatus, loadLikeCount, loadCommentCount, loadRepostStatus, loadRepostCount) → `ReviewDetailSocial.swift`
- [x] Extract comment/replies section (repliesSection, replyComposerView, postComment, loadComments, forceRefreshComments) → `ReviewDetailComments.swift`
- [x] Extract post content components (postHeader, postBody, postMetadata, artworkView, ratingRow, songInfo, headerRow, attachmentsMentions, postContentView) → `ReviewDetailContent.swift`
- [x] Extract deletion/action helpers (animatedDelete, deletePost, reportPost, editPost, isCurrentUserPost, refreshFavorite, loadAttachments, openAttachment, openAllAttachmentsInAppleMusic) → `ReviewDetailActions.swift`
- [x] Change necessary `private` properties to `internal` in ReviewDetailView.swift
- [x] Trim `ReviewDetailView.swift` from 1,523 → ~500-600 LOC (body + state + inits + sheet modifiers)
- [x] Keep FlexibleChipWrap, HeightReader, HeightPreferenceKey fileprivate helpers in main file
- [x] `./scripts/refactor_risk_scan.sh` (no protected file violations)
- [ ] Verify build (user will build)

## Step 5: Phase 7 — Testing Foundation ⬜ TODO
- [ ] Create `SnareTests/TestFixtures.swift` with shared helpers
- [ ] Migrate existing tests to Swift Testing (`@Test`, `#expect`) — already done, existing tests use Swift Testing
- [ ] Create `SnareTests/UsernameValidatorTests.swift` (15-20 cases)
- [ ] Create `SnareTests/AsyncUtilsTests.swift` (5 cases)
- [ ] Create `SnareTests/UserFavoriteExtensionTests.swift` (10 cases)
- [ ] Create `SnareTests/ListeningHistoryDisplayTests.swift` (10 cases)
- [ ] Verify all tests pass (user will verify)

---

## Execution Order

| # | Step | Files Changed | Risk | Status |
|---|------|---------------|------|--------|
| 1 | 5d: ProfileDataProviding protocol | 1 new, 2 modified | Low | ✅ Done |
| 2 | 6a: ProfileView decomposition | 1 modified, 4 new | Low | ✅ Done |
| 3 | 6b: FriendsView decomposition | 1 modified, 3 new | Low | ✅ Done |
| 4 | 6c: ReviewDetailView decomposition | 1 modified, 4 new | Medium | 🟡 Awaiting build/test |
| 5 | 7: Tests (fixtures + all test files) | 5 new, 0 modified | None | ⬜ Pending |

Steps are independently revertible. Testing (step 5) has zero production risk.

## Verification (each step)

1. Build in Xcode
2. Run tests
3. `./scripts/refactor_risk_scan.sh`
4. Confirm no protected file edits

## Notes

- Xcode project uses objectVersion 77 (PBXFileSystemSynchronizedRootGroup) — new files are auto-discovered, no project.pbxproj edits needed
- FriendsView extraction used **standalone structs** (not extensions) since the cards are self-contained components
- ProfileView extraction used **extensions on ProfileView** in separate files, requiring `private` → `internal` access changes
- ReviewDetailView decomposition will follow the extension pattern (like ProfileView) since the extracted code accesses shared @State properties
