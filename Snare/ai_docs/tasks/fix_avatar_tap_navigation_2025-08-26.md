# AI Task Planning Template - Fix Avatar Tap Navigation

> **About This Task:** Fix broken avatar tap functionality that was accidentally removed during performance optimization. The avatar carousel should open the RecentPlaysStoryView when tapped.

---

## 1. Task Overview

### Task Title
**Title:** [FIX] Restore Avatar Tap Navigation to RecentPlaysStoryView

### Goal Statement
**Goal:** Restore the missing avatar tap functionality in the HomeView carousel that allows users to tap on profile avatars to view their recent listening activity in a story-style interface. This was accidentally broken during the performance optimization task.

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
- Avatar carousel displays correctly with profile avatars and new music indicators
- Avatars are currently non-functional (no tap action)
- `RecentPlaysStoryView` exists and is properly configured with fullScreenCover
- `FollowingMusicViewModel` exists and has `selectUser()` method
- Performance optimization successfully implemented but broke existing navigation

---

## 3. Context & Problem Definition

### Problem Statement
During the performance optimization of the avatar carousel, the tap functionality was accidentally removed from the avatar buttons. Users can no longer tap on profile avatars to view recent listening activity in the story-style interface. This is a critical regression that breaks core user interaction.

### Success Criteria
- [x] Avatar tap opens RecentPlaysStoryView with selected profile
- [x] Story view displays correctly with listening history
- [x] Navigation preserves existing swipe functionality between profiles
- [x] Performance optimizations remain intact
- [x] **ALL existing functionality preserved** - No regressions or broken features

---

## 4. Development Mode Context

### Development Mode Context
- **🚨 Project Stage:** Production system - critical regression fix
- **Breaking Changes:** None allowed - this is a restoration of existing functionality
- **Data Handling:** No data changes required
- **User Base:** All users who use the avatar carousel
- **Priority:** High priority fix with minimal code changes

---

## 5. Technical Requirements

### Functional Requirements
- User can tap on any profile avatar in the carousel
- Tap action triggers `FollowingMusicViewModel.selectUser()` with selected profile
- RecentPlaysStoryView opens in fullScreenCover presentation
- Story view displays the selected profile's recent listening history
- Users can swipe between profiles within the story view
- Background preloading of listening history remains functional

### Non-Functional Requirements
- **Performance:** Maintain existing performance optimizations
- **Usability:** Restore intuitive tap interaction
- **Observability:** Preserve existing DEBUG logging

### Technical Constraints
- Must not modify the performance optimizations already implemented
- Must reuse existing `FollowingMusicViewModel` and `RecentPlaysStoryView`
- Must preserve existing preloading functionality

---

## 6. Data & Database Changes

### Database Schema Changes
- None required.

### Data Model Updates
- None required.

### Data Migration Plan
- N/A.

---

## 7. API & Backend Changes

### Data Access Pattern Rules
- No backend changes required.

### Server Actions
- N/A.

### Database Queries
- Existing queries remain unchanged.

---

## 8. Frontend Changes

### New Components
- None required.

### Page Updates
- `Snare/Views/Home/HomeView.swift`
  - Restore Button action in avatar carousel
  - Ensure proper Task handling for `FollowingMusicViewModel.selectUser()`
  - Preserve existing preloading functionality

### State Management
- Reuse existing `@State private var followingMusicVM: FollowingMusicViewModel?`
- Maintain lazy initialization pattern with `getFollowingMusicVM()`

---

## 9. Implementation Plan

1) **Analyze Current Code:**
   - Review the current avatar carousel implementation
   - Identify where the Button action was removed
   - Verify that RecentPlaysStoryView fullScreenCover is still intact

2) **Restore Button Action:**
   - Add back the Button action that calls `getFollowingMusicVM().selectUser(user)`
   - Preserve existing background preloading with `Task.detached`
   - Maintain ProfileViewModel refresh for current user taps

3) **Test Navigation:**
   - Verify avatar tap opens RecentPlaysStoryView
   - Confirm story view displays correct profile data
   - Test swipe navigation between profiles

---

## 10. Task Completion Tracking

### Real-Time Progress Tracking
- Track restoration of tap functionality
- Verify story view navigation works
- Confirm no performance regressions

---

## 11. File Structure & Organization

### Files to Modify:
- `Snare/Views/Home/HomeView.swift` (restore Button action in avatar carousel)

### Files to Verify:
- RecentPlaysStoryView (should be unchanged)
- FollowingMusicViewModel (should be unchanged)

---

## 12. AI Agent Instructions

### Implementation Workflow
🎯 **MANDATORY PROCESS:**
1. **BEFORE making ANY changes:** Thoroughly analyze existing functionality to understand what could be broken
2. **DURING implementation:** Preserve all existing user interactions, navigation flows, and feature behaviors
3. **AFTER changes:** Verify that all pre-existing functionality still works as expected

**Specific Instructions:**
- Restore ONLY the missing Button action - do not modify performance optimizations
- Maintain existing preloading and caching functionality
- Preserve lazy ViewModel initialization patterns

### Communication Preferences
- Concise updates with confirmation that navigation is restored
- No verbose explanations needed - this is a straightforward restoration

### Code Quality Standards
- Maintain existing code patterns and style
- Preserve performance optimizations
- Keep changes minimal and focused

---

## 13. Second-Order Impact Analysis

### Impact Assessment
- This fix restores critical user functionality without affecting performance
- No risk to existing optimizations or caching mechanisms
- Users will regain access to the story-style listening activity view

---

**Ready for implementation**: This is a straightforward restoration of accidentally removed functionality. The Button action needs to be added back to the avatar carousel while preserving all performance optimizations.
