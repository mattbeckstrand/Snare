# AI Task Planning Template - Starter Framework

> **About This Template:** This is a systematic framework for planning and executing technical projects with AI assistance. Use this structure to break down complex features, improvements, or fixes into manageable, trackable tasks that AI agents can execute effectively.

---

## 1. Task Overview

### Task Title
**Title:** First-time tutorial and sample content: unify logic and remove duplication

### Goal Statement
**Goal:** Make the first-time tutorial (first review prompt and phase overlays) consistent, single-sourced, and free from duplication across `HomeViewModel` and `HomeViewCacheManager`. Ensure sample content appears exactly when intended (no real followings and tutorial not completed) and disappears immediately after completion. Improve reliability without changing UX visuals.

---

## 2. Project Analysis & Current State

### Technology & Architecture
- **Frameworks & Versions:** SwiftUI, Combine
- **Language:** Swift (iOS)
- **Database & ORM:** Supabase (for `profiles.first_review_completed`)
- **UI & Styling:** SwiftUI overlays (cards and hints)
- **Authentication:** Supabase Auth (for user ID)
- **Key Architectural Patterns:** MVVM-ish

### Current State
- Tutorial flags live in `HomeViewModel` (`showFirstReviewPrompt`, `tutorialPhase`).
- Completion is stored in both `UserDefaults("first_review_completed_<uid>")` and `profiles.first_review_completed` with a fallback strategy.
- Sample content is injected in two places:
  - `HomeViewCacheManager.processActivityFeed(...)` inserts/removes sample items based on flags and followings.
  - `HomeViewModel.fetchFollowingActivityOptimized()` also prepends sample items when `showFirstReviewPrompt` is true.
- Overlays are shown from `HomeView` based on `tutorialPhase`.

---

## 3. Context & Problem Definition

### Problem Statement
Duplication of sample-content insertion across layers leads to drift, double inserts, or mismatches depending on which path the data came from (cache vs direct VM). This complicates maintenance and can produce inconsistent UI for new users. Tutorial phase advancement is fine but needs a clearly defined single source of truth for sample-content rendering.

### Success Criteria
- [ ] Only one place is responsible for inserting/removing sample items
- [ ] Tutorial overlays appear in the same conditions as before; visuals unchanged
- [ ] Completing tutorial immediately removes sample items and updates DB/local flags
- [ ] No duplicate sample items even under refresh or cache paths
- [ ] Existing functionality preserved

---

## 4. Development Mode Context

### Development Mode Context
- **🚨 Project Stage:** Production app
- **Breaking Changes:** Avoid; keep UX identical
- **Data Handling:** Maintain existing flags and update paths
- **User Base:** All new users on Home
- **Priority:** Stability and clarity

---

## 5. Technical Requirements

### Functional Requirements
- Define a single insertion point for sample items; prefer `HomeViewCacheManager` as the centralized cache layer.
- Remove duplicate insertion from `HomeViewModel.fetchFollowingActivityOptimized()`.
- Keep tutorial state transitions and completion persistence as is.

### Non-Functional Requirements
- **Performance:** No regressions; keep caching behavior and timeouts intact
- **Usability:** Overlays and hints unchanged

### Technical Constraints
- Do not change DB schema or model types
- Keep `HomeView` overlays and `HomeViewModel` phase machine intact

---

## 6. Data & Database Changes

### Database Schema Changes
None.

### Data Model Updates
None.

### Data Migration Plan
None required.

---

## 7. API & Backend Changes

### Data Access Pattern Rules
- Maintain sample-content decision in cache manager to ensure consistency across screens using cached data.

### Server Actions
None.

### Database Queries
Existing profile fetch to check `first_review_completed` remains unchanged.

---

## 8. Frontend Changes

### New Components
None.

### Page Updates
- `Snare/ViewModels/HomeViewModel.swift`: Remove the local insertion of `SampleContent.items` in `fetchFollowingActivityOptimized()`.
- `Snare/Services/HomeViewCacheManager.swift`: Keep existing sample-content handling; ensure deduplication guard remains.

### State Management
- Continue using `HomeViewModel` as the single source for `tutorialPhase` and `showFirstReviewPrompt`.

---

## 9. Implementation Plan

1) Remove VM-level sample insertion
   - Delete the `processedFeed.insert(contentsOf: SampleContent.items, at: 0)` block under `if self.showFirstReviewPrompt` in `HomeViewModel.fetchFollowingActivityOptimized()`.

2) Verify cache-layer behavior
   - Confirm `HomeViewCacheManager.processActivityFeed(...)` handles sample items exclusively and removes them after completion or when real followings exist.

3) QA
   - New user with no followings: sample items appear once, not duplicated; disappear after completing the tutorial or acquiring a real following.
   - Refresh and cache scenarios do not duplicate items.

---

## 10. Task Completion Tracking

### Real-Time Progress Tracking
- Check off Implementation Plan items; note test outcomes for each scenario.

---

## 11. File Structure & Organization

- `Snare/ViewModels/HomeViewModel.swift`
- `Snare/Services/HomeViewCacheManager.swift`

---

## 12. AI Agent Instructions

### Implementation Workflow
🎯 **MANDATORY PROCESS:**
1. BEFORE: Identify all sample-content insertion sites; confirm exact conditions.
2. DURING: Remove VM insertion; keep cache logic; add prints for verification.
3. AFTER: Test all scenarios including refresh and cached paths.

### Communication Preferences
- Minimal edits; print-based debugging; do not refactor broadly.

### Code Quality Standards
- Avoid dead code; retain existing formatting and style.

---

## 13. Second-Order Impact Analysis

### Impact Assessment
- Risk of sample items disappearing if cache path fails; mitigate by confirming fallback paths and ensuring no early returns clear content incorrectly.

---

**🎯 Ready to Plan Your Next Project?**

This template gives you the framework - now fill it out with your specific project details! 

*This template is part of ShipKit - AI-powered development workflows and templates*  
*Get the complete toolkit at: https://shipkit.ai*


