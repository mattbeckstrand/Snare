# Snare Refactor Charter

## Purpose
Reduce crash risk, duplication, and maintenance cost while preserving product behavior.

## Refactor Contract
1. No user-visible behavior changes.
2. No copy/text changes.
3. No API/schema changes.
4. No changes to artwork pulling and listening-history deduplication providers.

## Protected Files (Do Not Edit)
1. `Snare/Services/ProfileAndMedia/ArtworkService.swift`
2. `Snare/Services/ProfileAndMedia/ItunesArtworkService.swift`
3. `Snare/Services/ProfileAndMedia/ArtistArtworkService.swift`
4. `Snare/Services/Music/AppleMusic/AppleMusicDeduplicationService.swift`
5. `Snare/Services/DataAndState/ListeningHistoryService.swift`
6. `Snare/Services/Music/UnifiedSongService.swift`
7. `Snare/Services/SupabaseService.swift` listening-history artwork normalization sections

## Scope Rules
1. One subsystem per PR.
2. Keep PRs small and reversible.
3. Do not combine structural moves and logic changes in one PR.
4. Any discovered bug fix outside refactor scope goes to a separate follow-up PR.

## Merge Gates
1. Protected-file check passes.
2. Risk scan report reviewed.
3. Automated tests pass.
4. Manual smoke checklist completed for touched flows.

## Rollback Policy
1. Every PR must be independently revertible.
2. If parity fails in fixtures or smoke tests, revert PR and split into smaller steps.
