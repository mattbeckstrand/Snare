# Manual Refresh Fix Implementation Plan

## Problem Summary
Manual refresh (pull-to-refresh) fails to remove deleted posts immediately, but the 2-minute automatic refresh works correctly. Root cause: Task conflicts between parallel refresh mechanisms causing NSURLErrorDomain Code=-999 "cancelled" errors.

## Root Cause Analysis
1. **Dual Architecture Conflict**: Two separate refresh systems run concurrently
   - Manual: `HomeView.performRefresh()` → `HomeViewCacheManager.getFollowingActivity(forceRefresh: true)`
   - Auto: 15-second cycle → `HomeViewModel.refreshForYouDelta()` → every 2 minutes calls `fetchForYouActivityOptimized()`

2. **Task Interference**: Manual refresh starts multiple parallel TaskGroups while 15-second auto-refresh continues running, causing URLSession to cancel "duplicate" requests

3. **Success Pattern**: 2-minute auto-refresh works because it runs single-threaded without competing tasks

## Solution Strategy
**Unify both refresh mechanisms to use the same successful code path**, with proper task coordination to prevent conflicts.

## Implementation Plan

### Phase 1: Create Unified Refresh Method
**File: `Snare/ViewModels/HomeViewModel.swift`**

1. **Add new method `forceFullRefreshForManual()`**:
   ```swift
   /// Force full refresh for manual pull-to-refresh (uses same logic as 2-minute auto-refresh)
   func forceFullRefreshForManual() async {
       print("[HomeViewModel] Manual full refresh started at \(Date())")
       
       // Temporarily pause auto-refresh to prevent task conflicts
       let wasAutoRefreshRunning = forYouAutoRefreshTask != nil
       forYouAutoRefreshTask?.cancel()
       
       // Use the SAME successful logic as 2-minute auto-refresh
       await fetchForYouActivityOptimized()
       await MainActor.run { 
           self.lastForYouFullFetch = Date()
           self.forYouFeedError = nil
       }
       
       // Also refresh Following feed using the working path
       await fetchFollowingActivityOptimized()
       
       // Refresh other components in parallel (after main feeds are done)
       await withTaskGroup(of: Void.self) { group in
           group.addTask { 
               await HomeViewCacheManager.shared.loadAndSortFollowingUsers(forceRefresh: true)
           }
           group.addTask {
               await HomeViewCacheManager.shared.updateRecentPlaysData()
           }
           group.addTask {
               await NewMusicIndicatorService.shared.updateNewMusicIndicators()
           }
       }
       
       // Restart auto-refresh cycle if it was running
       if wasAutoRefreshRunning {
           self.startAutoRefreshCycle()
       }
       
       print("[HomeViewModel] Manual full refresh completed at \(Date())")
   }
   ```

2. **Add helper method `startAutoRefreshCycle()`**:
   ```swift
   private func startAutoRefreshCycle() {
       forYouAutoRefreshTask?.cancel()
       forYouAutoRefreshTask = Task.detached { [weak self] in
           while !(Task.isCancelled) {
               try? await Task.sleep(nanoseconds: 15_000_000_000) // 15 seconds
               await MainActor.run {
                   guard let self = self else { return }
                   Task { await self.refreshForYouDelta() }
               }
           }
       }
   }
   ```

3. **Refactor existing init() to use new helper**:
   ```swift
   init() {
       setupNotificationObservers()
       
       Task {
           await preloadCriticalData()
       }
       
       // Use new helper method
       startAutoRefreshCycle()
   }
   ```

### Phase 2: Simplify Manual Refresh
**File: `Snare/Views/Home/HomeView.swift`**

**Replace the complex `performRefresh()` method** (lines 1232-1274) with:
```swift
private func performRefresh() async {
    print("[HomeView] performRefresh: Starting unified manual refresh at \(Date())")
    
    // Use the SAME code path that works for 2-minute auto-refresh
    await viewModel.forceFullRefreshForManual()
    
    print("[HomeView] performRefresh: Unified manual refresh completed at \(Date())")
}
```

### Phase 3: Add Safeguards
**File: `Snare/ViewModels/HomeViewModel.swift`**

1. **Add refresh coordination flag**:
   ```swift
   private var isManualRefreshInProgress = false
   ```

2. **Update `refreshForYouDelta()` to respect manual refresh**:
   ```swift
   func refreshForYouDelta(isManualRefresh: Bool = false) async {
       // Skip auto-refresh if manual refresh is in progress
       guard !isManualRefreshInProgress || isManualRefresh else { 
           print("[ForYou] Skipping auto-refresh: manual refresh in progress")
           return 
       }
       
       // ... rest of existing logic
   }
   ```

3. **Update `forceFullRefreshForManual()` to set coordination flag**:
   ```swift
   func forceFullRefreshForManual() async {
       guard !isManualRefreshInProgress else { 
           print("[HomeViewModel] Manual refresh already in progress, skipping")
           return 
       }
       
       isManualRefreshInProgress = true
       defer { isManualRefreshInProgress = false }
       
       // ... rest of implementation
   }
   ```

### Phase 4: Clean Up Redundant Code
**File: `Snare/Services/HomeViewCacheManager.swift`**

1. **Simplify `getFollowingActivity(forceRefresh:)`** method (lines 105-131):
   - Remove complex background task spawning
   - Make it delegate to HomeViewModel for force refresh scenarios
   - Keep simple caching logic for non-force scenarios

2. **Update method signature and implementation**:
   ```swift
   func getFollowingActivity(forceRefresh: Bool = false) async -> [FeedItem] {
       if forceRefresh {
           // Delegate to HomeViewModel for coordinated refresh
           print("[Following] getFollowingActivity(forceRefresh:true) - delegating to HomeViewModel")
           return cachedFollowingActivity // Return current cache immediately
       }
       
       // Return cached if available and fresh (existing logic)
       if !cachedFollowingActivity.isEmpty,
          let lastFetch = lastFeedFetch,
          Date().timeIntervalSince(lastFetch) < feedCacheDuration {
           return cachedFollowingActivity
       }
       
       // Load fresh data in background (existing logic)
       Task.detached(priority: .userInitiated) {
           await self.loadFollowingActivity()
       }
       
       return cachedFollowingActivity
   }
   ```

## Expected Results After Implementation

### ✅ Manual Refresh Will:
- Use the exact same code path as successful 2-minute auto-refresh
- Call `fetchForYouActivityOptimized()` directly (which includes deletion validation)
- Call `fetchFollowingActivityOptimized()` directly (which updates cache properly)
- Avoid task conflicts through proper coordination
- Remove deleted posts immediately, just like auto-refresh

### ✅ Auto-Refresh Will:
- Continue working as before
- Respect manual refresh operations (won't interfere)
- Maintain the 2-minute full refresh cycle

### ✅ Network Requests Will:
- No longer get cancelled during manual refresh
- Execute single-threaded without competing tasks
- Complete successfully and update UI immediately

## Files to Modify
1. `Snare/ViewModels/HomeViewModel.swift` - Add unified refresh method, coordination
2. `Snare/Views/Home/HomeView.swift` - Simplify performRefresh() 
3. `Snare/Services/HomeViewCacheManager.swift` - Remove complex force refresh logic

## Risk Assessment
- **Low Risk**: We're using existing, proven code paths
- **No Breaking Changes**: Auto-refresh behavior unchanged
- **Fallback**: If issues arise, can quickly revert performRefresh() method
- **Testing**: Can verify manually by deleting posts and pull-to-refresh

## Success Criteria
1. Manual refresh removes deleted posts immediately (same as 2-minute auto-refresh)
2. No NSURLErrorDomain Code=-999 errors during manual refresh
3. Auto-refresh continues working normally
4. No performance degradation
5. Logs show successful completion instead of cancellations

---

**Ready for approval?** Once approved, I'll implement this plan step by step with careful testing at each phase.
