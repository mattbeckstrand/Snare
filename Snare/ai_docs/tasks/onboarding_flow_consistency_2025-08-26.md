# AI Task Planning Template - Starter Framework

> **About This Template:** This is a systematic framework for planning and executing technical projects with AI assistance. Use this structure to break down complex features, improvements, or fixes into manageable, trackable tasks that AI agents can execute effectively.

---

## 1. Task Overview

### Task Title
**Title:** Fix onboarding flow state consistency and step ordering

### Goal Statement
**Goal:** Ensure the onboarding flow always proceeds in a consistent sequence across app restarts and all branches: Profile → Platform selection (or platformless choice) → Notification permission → Welcome slides → Main app. Eliminate early completion states that skip steps, and reconcile local vs database flags so they never diverge. This improves reliability, user trust, and analytics correctness for onboarding completion.

---

## 2. Project Analysis & Current State

### Technology & Architecture
- **Frameworks & Versions:** SwiftUI, Combine, MusicKit, UserNotifications, Supabase Swift
- **Language:** Swift (iOS)
- **Database & ORM:** Supabase (Postgres via PostgREST)
- **UI & Styling:** SwiftUI
- **Authentication:** Supabase Auth
- **Key Architectural Patterns:** MVVM-ish (Views, ViewModels, Services)

### Current State
- Routing is driven by `AuthViewModel.authState` in `RootView`.
- `checkOnboardingStateOptimized()` uses `UserDefaults("onboarding_completed_<uid>")` as a fast path; otherwise fetches profile and checks `profile.onboarding_completed`.
- `ProfileCreationView.saveProfile()` sets `onboarding_completed: true` immediately (DB), then moves to `.onboardingPlatform`. If the app restarts, startup may route straight to `.complete`, skipping subsequent steps.
- `MusicPlatformConnectView` OAuth callback sets `authState = .complete`, skipping notifications and welcome slides.
- Platformless path (`PlatformlessOnboardingView`) sets `.complete` immediately.
- `completeWelcomeSlides()` also sets DB flag and local cache, then `.complete`.

---

## 3. Context & Problem Definition

### Problem Statement
Onboarding steps can be skipped due to early setting of completion state in multiple places and inconsistent transitions across branches (platform connect, platformless, restart). Local `UserDefaults` and DB flags can diverge and short-circuit intended steps, causing users to miss notifications and welcome slides.

### Success Criteria
- [ ] No code path sets `authState = .complete` prior to finishing Welcome Slides
- [ ] App restart after profile creation resumes at the correct next onboarding step, not `.complete`
- [ ] Platformless path proceeds to Notifications → Welcome Slides (or an explicit, documented decision to skip them is implemented consistently)
- [ ] Local and DB onboarding-completed flags converge and are set only at the final step
- [ ] Existing functionality preserved (sign-in/out, session restore, password reset, deep links)
- [ ] Minimal UI flicker; performance unchanged

---

## 4. Development Mode Context

### Development Mode Context
- **🚨 Project Stage:** Production app
- **Breaking Changes:** Avoid; preserve existing user experiences
- **Data Handling:** No destructive changes; flags must remain accurate
- **User Base:** All new users (especially first run)
- **Priority:** Stability and correctness over speed

---

## 5. Technical Requirements

### Functional Requirements
- App must derive onboarding progression from a single source of truth and only mark completion at the final slide step.
- After successful platform connect or skipping platform, transition to `.onboardingNotifications`.
- Platformless path must transition to `.onboardingNotifications` and then `.onboardingWelcome` (unless explicitly decided otherwise, documented, and implemented consistently).
- Only after Welcome Slides completion: set `profiles.onboarding_completed = true` and `UserDefaults("onboarding_completed_<uid>") = true`.

### Non-Functional Requirements
- **Performance:** No observable regressions; startup unchanged
- **Security:** No changes to auth/secret handling
- **Usability:** Maintain current UI design and accessibility

### Technical Constraints
- Must not refactor broadly beyond targeted changes in `AuthViewModel` and onboarding views
- Must keep DB schema unchanged

---

## 6. Data & Database Changes

### Database Schema Changes
None.

### Data Model Updates
None.

### Data Migration Plan
None required; ensure local cache aligns with DB at final step.

---

## 7. API & Backend Changes

### Data Access Pattern Rules
- Keep profile updates in `ProfileService`/`SupabaseService`; only move writes to the final step if currently earlier.

### Server Actions
- Update `profiles.onboarding_completed = true` only once at the final step (Welcome slides completion).

### Database Queries
- Reuse existing profile update calls; remove earlier writes.

---

## 8. Frontend Changes

### New Components
None.

### Page Updates
- `Snare/ViewModels/AuthViewModel.swift`: centralize transitions, remove early `.complete` in OAuth callback, ensure platformless goes to notifications then slides, only finalize in `completeWelcomeSlides()`.
- `Snare/Views/ProfileCreationView.swift`: stop marking onboarding complete at profile creation.
- `Snare/Views/MusicPlatformConnectView.swift`: on success/skip, go to `.onboardingNotifications` only (no `.complete`).
- `Snare/Views/Onboarding/PlatformlessOnboardingView.swift`: proceed to `.onboardingNotifications` instead of `.complete`.
- `Snare/Views/NotificationPermissionView.swift`: keep calling `completeOnboarding()` which should set `.onboardingWelcome` (already does).
- `Snare/Views/RootView.swift`: no changes expected (routes by `authState`).

### State Management
- Single point to set onboarding completion flags: `completeWelcomeSlides()`.
- Ensure `checkOnboardingStateOptimized()` does not short-circuit to `.complete` unless DB says completed; after moving write to final step, this remains correct.

---

## 9. Implementation Plan

1) Adjust Profile step
   - Remove `onboarding_completed: true` from `ProfileCreationView.saveProfile()` and any related `ProfileService.completeOnboardingProfile` write for completion.

2) Adjust Platform connect/skip
   - Ensure `MusicPlatformConnectView` sets next state to `.onboardingNotifications` (already via `didConnectPlatform()`), and remove any direct `.complete` transitions (e.g., OAuth callback).

3) Adjust Platformless path
   - Change `continueAsPlatformlessUser` to route to `.onboardingNotifications` (not `.complete`).

4) Finalize only at Welcome Slides
   - Keep `completeWelcomeSlides()` as the only place that writes `onboarding_completed` to DB and sets local cache; then set `.complete`.

5) Restart correctness
   - Verify cold start after each step resumes the correct state by DB/local checks.

6) QA
   - Fresh user happy path (profile → platform connect → notifications → slides → content)
   - Fresh user skip platform path
   - Platformless path
   - App restarts after each step

---

## 10. Task Completion Tracking

### Real-Time Progress Tracking
- Update this doc with checkboxes for each Implementation Plan item and brief notes per testing scenario.

---

## 11. File Structure & Organization

- `Snare/ViewModels/AuthViewModel.swift`
- `Snare/Views/ProfileCreationView.swift`
- `Snare/Views/MusicPlatformConnectView.swift`
- `Snare/Views/Onboarding/PlatformlessOnboardingView.swift`
- `Snare/Views/NotificationPermissionView.swift`
- `Snare/Views/RootView.swift` (verify only)

---

## 12. AI Agent Instructions

### Implementation Workflow
🎯 **MANDATORY PROCESS:**
1. BEFORE making ANY changes: Analyze current onboarding code paths; list all places `.complete` is set.
2. DURING implementation: Preserve all existing behavior except targeted transitions; keep UI untouched.
3. AFTER changes: Manually test all state progressions and restarts; print debug logs on transitions.

### Communication Preferences
- Minimal changes; pragmatic fixes; get explicit approval before large refactors.
- Prefer print statements for debugging.

### Code Quality Standards
- Small, clear edits; avoid broad catch blocks and dead code; match existing style.

---

## 13. Second-Order Impact Analysis

### Impact Assessment
- Risk of users getting stuck if a transition is removed incorrectly; mitigate by adding prints and testing restarts.
- Ensure no regressions in password reset deep links and session restoration.

---

**🎯 Ready to Plan Your Next Project?**

This template gives you the framework - now fill it out with your specific project details! 

*This template is part of ShipKit - AI-powered development workflows and templates*  
*Get the complete toolkit at: https://shipkit.ai*


