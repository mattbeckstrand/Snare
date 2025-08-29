# AI Task Planning Template - Starter Framework

> About This Task: Minimal, surgical changes to make DMs reliable by unifying auth with the Supabase SDK, removing hand-rolled REST for DMs, and limiting realtime to the thread view.

---

## 1. Task Overview

### Task Title
**Title:** DMs simplification 1 — unify SDK auth and thread-only realtime

### Goal Statement
**Goal:** Ensure DMs work predictably by (1) binding the signed-in user session to the Supabase SDK so all DB and Realtime calls use the correct JWT, (2) replacing hand-rolled REST calls for conversations/messages with SDK queries, and (3) scoping realtime to just the open thread. This fixes empty lists and -1011 websocket errors with minimal code changes and preserves existing UI.

---

## 2. Project Analysis & Current State

### Technology & Architecture
- **Frameworks & Versions:** iOS (Swift/SwiftUI), Supabase Swift SDK, Combine
- **Language:** Swift 5
- **Database & SDK:** Postgres (Supabase), Supabase Swift SDK + PostgREST
- **UI & Styling:** SwiftUI
- **Authentication:** Supabase Auth (JWT)
- **Key Patterns:** MVVM, single `SupabaseService` shared client

### Current State
- Conversation list and message fetches mix manual `URLRequest` (anon key) and SDK calls → header/token drift.
- Realtime connects with anon JWT → handshake fails (-1011) and no live updates.
- Some create/check paths use the user token, so existence checks succeed but lists are empty due to RLS.
- A publisher-based `sendDirectMessage` hardcodes `sender_id: "system"` (unused but risky).

---

## 3. Context & Problem Definition

### Problem Statement
DMs show empty lists and realtime fails because requests and sockets often use the anon key instead of the user JWT. RLS hides data and the websocket handshake is rejected. The mixture of REST and SDK increases mistakes.

### Success Criteria
- [ ] Conversation list returns the known conversation for the logged-in user
- [ ] Opening a conversation loads messages (non-empty, ordered)
- [ ] Realtime handshake succeeds; new messages appear in an open thread
- [ ] No -1011 websocket errors; no anon Authorization on protected calls
- [ ] ALL existing functionality preserved (navigation, UI, other features)

---

## 4. Development Mode Context

### Development Mode Context
- **🚨 Project Stage:** Active development with production concerns
- **Breaking Changes:** Avoid; minimal, surgical edits only
- **Data Handling:** Preserve all data; no destructive ops
- **User Base:** Existing users/internal testers
- **Priority:** Stability and correctness first; minimal surface area changes

---

## 5. Technical Requirements

### Functional Requirements
- User can view conversation list that includes them
- User can open a conversation and view all messages
- User can send a message; it appears locally and via realtime
- System updates the open thread in near real-time (or polling fallback)

### Non-Functional Requirements
- **Performance:** Query returns < 300ms in typical conditions; realtime connect completes without errors
- **Security:** All protected calls use user JWT; RLS enforced
- **Usability:** No UI changes; behavior matches expectations

### Technical Constraints
- Must reuse existing models/view models and UI flows
- Keep `SupabaseService` as the single integration point
- Avoid broad refactors; no schema changes beyond indexes/policies

---

## 6. Data & Database Changes

### Database Schema Changes
- Add GIN index for overlaps queries:
  ```sql
  CREATE INDEX IF NOT EXISTS idx_conversations_participant_ids_gin
    ON public.conversations USING GIN (participant_ids);
  ```

### Data Model Updates
- None required; reuse `Conversation` and `DirectMessage` models

### Data Migration Plan
- None; policy/index-only updates

---

## 7. API & Backend Changes

### Data Access Pattern Rules
- Use Supabase Swift SDK for all DM reads/writes
- Do not use manual `URLRequest` for conversations/messages

### Server Actions (Policies/Realtime)
- Enable Realtime on `public.direct_messages`
- RLS (high-level intent):
  - conversations: select/insert if `auth.uid()` is in `participant_ids`
  - direct_messages: select if message’s conversation includes `auth.uid()`
  - direct_messages: insert if `sender_id = auth.uid()` and conversation includes `auth.uid()`

### Database Queries (SDK)
- Conversations: `.from("conversations").select().overlaps("participant_ids", value: [userId]).order("updated_at", descending: true)`
- Messages: `.from("direct_messages").select().eq("conversation_id", value: convoId).order("timestamp", ascending: true)`

---

## 8. Frontend Changes

### New Components
- None

### Page Updates
- `MessagesView` remains the same structurally
- `ConversationThreadView` unchanged in layout

### State Management
- View models keep same shape; they call updated `SupabaseService` methods

---

## 9. Implementation Plan

1) Bind SDK to user session
- On sign-in/sign-out, set the session on `SupabaseClient` so `.database` and `.realtime` carry the user JWT
- Verify token prefix logs match `AuthService`

2) Switch DM reads to SDK
- Replace manual REST in `fetchConversations` and `fetchDirectMessages` with SDK queries
- Keep signatures the same for callers

3) Simplify realtime
- Keep `subscribeToMessages(conversationId:)` only for the open thread
- Remove/skip global “all messages” subscription (optional polling fallback)

4) Remove risky API path
- Stop exposing/using publisher-based `sendDirectMessage` that sets `sender_id: "system"`
- Use existing `sendDirectMessageAsync`

5) Verify RLS/Realtime
- Confirm policies enabled and Realtime table on
- Add the GIN index

---

## 10. Task Completion Tracking

### Real-Time Progress Tracking
- Log key checkpoints to console: session binding, query counts, realtime subscribe/connect outcome
- Validate success criteria checklist before closing

---

## 11. File Structure & Organization

- `Snare/Services/SupabaseService.swift` (auth binding, SDK queries, realtime scope)
- `Snare/ViewModels/Messages/ConversationListViewModel.swift` (no interface change)
- `Snare/ViewModels/Messages/ConversationThreadViewModel.swift` (uses existing async send, realtime)
- Supabase: policies/index/Realtime toggles (no app code)

---

## 12. AI Agent Instructions

### Implementation Workflow
1. BEFORE: review current DM code paths; identify any coupling
2. DURING: make minimal edits; keep signatures and UI flows intact
3. AFTER: verify lists populate, thread loads, realtime works; no -1011 errors

### Communication Preferences
- Keep changes minimal and clearly logged; explain any risk

### Code Quality Standards
- Clear naming, early returns, avoid deep nesting; prefer async/await for new calls

---

## 13. Second-Order Impact Analysis

### Impact Assessment
- Reduced complexity decreases auth drift risk across the app
- Thread-only realtime reduces network load and error surface
- Future: optional “last message” preview can be added once the core is stable

---

**Ready for implementation in a new chat.**


