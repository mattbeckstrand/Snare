# AI Task Planning Template - Starter Framework

> **About This Template:** This is a systematic framework for planning and executing technical projects with AI assistance. Use this structure to break down complex features, improvements, or fixes into manageable, trackable tasks that AI agents can execute effectively.

---

## 1. Task Overview

### Task Title
**Title:** Smooth tutorial step flow on Home (Welcome → … → Switch to For You)

### Goal Statement
**Goal:** Ensure the Home tutorial steps advance instantly and smoothly on tap. When a user taps a tutorial CTA (e.g., “Welcome to Home”), the current overlay should disappear immediately and the next overlay should appear without delays, jank, or odd navigation behavior. Keep the implementation as simple as possible while preserving current app behavior.

---

## 2. Project Analysis & Current State

### Technology & Architecture
- **Frameworks & Versions:** SwiftUI (iOS)
- **Language:** Swift
- **Database & Services:** Supabase, local UserDefaults
- **UI & Styling:** SwiftUI Views with overlays in `HomeView`
- **Authentication:** Supabase auth via `AuthService`/`AuthViewModel`
- **Key Architectural Patterns:** MVVM with services and caches (e.g., `HomeViewModel`, `HomeViewCacheManager`)

### Current State
- Tutorial is driven by `HomeViewModel.TutorialPhase` with overlays in `HomeView` (`FeedIntroOverlay`, `CarouselIntroOverlay`, plus hint, final “switch to For You” hint).
- Tapping the first “Welcome to Home” tutorial button sometimes causes delays or odd transitions instead of an instant step advance.
- We recently adjusted the flow to end with a “switch to For You” step and ensured Home defaults to Following during tutorial.

## 3. Context & Problem Definition

### Problem Statement
The first tutorial CTA (“Welcome to Home”) does not advance smoothly. On tap, the overlay should disappear instantly and the next one should appear. Instead, there is lag/weird behavior. We need crisp, deterministic step-to-step transitions with no heavy work tied to the button tap.

### Success Criteria
- [ ] Tap on any tutorial CTA advances to the next step within ~100ms (visual feedback immediately)
- [ ] Overlay disappears instantly; next overlay appears smoothly (opacity/scale is fine)
- [ ] No network calls or heavy refresh triggered directly by the tutorial button tap
- [ ] Tutorial starts on Home → Following during tutorial
- [ ] Final step teaches switching to “For You” and completes tutorial on selection
- [ ] ALL existing functionality preserved – no regressions to Home feeds, caching, or deep links

---

## 4. Development Mode Context

### Development Mode Context
- **🚨 Project Stage:** Production app, iterative improvements
- **Breaking Changes:** Avoid – keep changes localized and reversible
- **Data Handling:** No schema changes; use existing `UserDefaults` flags
- **User Base:** All new users (and any users who haven’t completed tutorial)
- **Priority:** Smoothness and reliability over new features; minimal risk

---

## 5. Technical Requirements

### Functional Requirements
- User taps tutorial CTA → immediately advances to next phase (no waiting)
- Tutorial overlays should render based solely on `tutorialPhase` state
- Final step: on switching to For You, tutorial completes and persists
- Keep tutorial on Following until completion (unless deep link is active)

### Non-Functional Requirements
- **Performance:** Visible transition within ~100ms; no perceived lag
- **Usability:** Simple transitions; minimal motion to reduce jank
- **Reliability:** Deterministic state transitions on main thread

### Technical Constraints
- Keep edits minimal and localized to `HomeViewModel` and `HomeView`
- Do not change database schema or shared service contracts

---

## 6. Data & Database Changes

### Database Schema Changes
- None

### Data Model Updates
- Reuse existing `TutorialPhase` enum and flags

### Data Migration Plan
- Not applicable

---

## 7. API & Backend Changes

### Data Access Pattern Rules
- No backend changes required

### Server Actions
- None

### Database Queries
- None

---

## 8. Frontend Changes

### New Components
- None (reuse existing overlays)

### Page Updates
- `Snare/Views/Home/HomeView.swift`: Ensure overlay CTA handlers only update `tutorialPhase` and do not trigger heavy work; keep transitions lightweight
- `Snare/ViewModels/HomeViewModel+FirstReview.swift`: Guarantee `advanceTutorial()` is a pure, fast state transition; no network or cache invalidation on step advance

### State Management
- Single source of truth: `HomeViewModel.tutorialPhase`
- Button taps call `advanceTutorial()` on main thread; strictly state-only

---

## 9. Implementation Plan
- Step 1: Audit current tap handlers in overlays to ensure they only call `advanceTutorial()` (no refresh or navigation)
- Step 2: Make `advanceTutorial()` strictly state transitions (no I/O). Keep persistence to final completion (`dismissFirstReviewPrompt()`), not during intermediate steps
- Step 3: Apply immediate UI transitions in `HomeView` (e.g., `.transition(.opacity)` and `withAnimation(.easeInOut(duration: 0.15))`)
- Step 4: Ensure tutorial stays on Following during any tutorial phase
- Step 5: Add minimal print logs for tap and phase transitions for debugging
- Step 6: Verify deep links/sheets do not suppress overlays; if active, resume overlays after dismissal

---

## 10. Task Completion Tracking

### Real-Time Progress Tracking
- Update console prints for phase transitions (start/end)
- Confirm acceptance criteria in a quick manual test path (fresh user / incomplete tutorial)

---

## 11. File Structure & Organization
- Modify: `Snare/Views/Home/HomeView.swift`
- Modify: `Snare/ViewModels/HomeViewModel+FirstReview.swift`
- No new files

---

## 12. AI Agent Instructions

### Implementation Workflow
1. BEFORE changes: skim current overlay tap handlers and `advanceTutorial()`; list any non-state side-effects
2. DURING: keep tap → phase change only; avoid network/refresh operations on intermediate steps
3. AFTER: validate smoothness (<=100ms) and final completion on For You selection

### Communication Preferences
- Keep logs minimal but clear (print statements)

### Code Quality Standards
- Simple, readable code; no refactors beyond what’s needed for responsiveness

---

## 13. Second-Order Impact Analysis

### Impact Assessment
- Potential conflicts with deep link sheets or review composer overlays; verify resume behavior
- Ensure no feed reload is triggered by tutorial transitions, to avoid frame drops

---

Ready to implement once this task is run.
