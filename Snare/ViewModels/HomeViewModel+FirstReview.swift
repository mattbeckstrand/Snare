import Foundation
import Supabase
import SwiftUI

extension HomeViewModel {
    /// Call when user explicitly dismisses the first-review prompt.
    func advanceTutorial() {
        // Tutorial flow removed. Keep this as a no-op that ensures state is cleared.
        let oldPhase = tutorialPhase
        let nextPhase: TutorialPhase = .none
        if nextPhase != oldPhase {
            tutorialPhase = nextPhase
            print("[Tutorial] advanceTutorial (deprecated): \(oldPhase) -> none")
            // Preserve notification for any lingering observers
            NotificationCenter.default.post(name: NSNotification.Name("TutorialPhaseChanged"), object: nextPhase)
        }
    }
    
    func dismissFirstReviewPrompt() {
        // Tutorial removed. Keep as a thin wrapper to clear UI state and caches.
        self.showFirstReviewPrompt = false
        self.tutorialPhase = .none
        NotificationCenter.default.post(name: NSNotification.Name("TutorialPhaseChanged"), object: TutorialPhase.none)
        print("[Tutorial] dismissFirstReviewPrompt (deprecated): cleared tutorial state")
        ProfileService.shared.invalidateCurrentUserProfileCache()
        SharedDataManager.shared.invalidateProfileCache()
        Task { await HomeViewCacheManager.shared.gentleRefreshAllData() }
        if let uid = AuthService.shared.session?.user.id {
            UserDefaults.standard.set(true, forKey: "first_review_completed_\(uid.uuidString)")
        }
    }
}