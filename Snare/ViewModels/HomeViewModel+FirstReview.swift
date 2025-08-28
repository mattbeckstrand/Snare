import Foundation
import Supabase
import SwiftUI

extension HomeViewModel {
    /// Call when user explicitly dismisses the first-review prompt.
    func advanceTutorial() {
        let oldPhase = tutorialPhase
        var nextPhase = tutorialPhase

        switch tutorialPhase {
        case .feedIntro:
            nextPhase = .carouselIntro
        case .carouselIntro:
            nextPhase = .plusIntro
        case .plusIntro:
            // Immediately teach switching to For You; no review required
            print("[Tutorial] PlusIntro -> switchToForYouIntro (plus tapped or continue)")
            nextPhase = .switchToForYouIntro
        case .songIntro:
            // Move to final step: ask user to switch to For You
            nextPhase = .switchToForYouIntro
        default:
            break
        }

        if nextPhase != oldPhase {
            tutorialPhase = nextPhase
            print("[Tutorial] advanceTutorial: \(oldPhase) -> \(nextPhase)")
            
            // Post notification to trigger UI update in HomeView
            NotificationCenter.default.post(name: NSNotification.Name("TutorialPhaseChanged"), object: nextPhase)
        }
    }
    
    func dismissFirstReviewPrompt() {
        self.showFirstReviewPrompt = false
        self.tutorialPhase = .none
        
        // Post notification to trigger UI update in HomeView
        NotificationCenter.default.post(name: NSNotification.Name("TutorialPhaseChanged"), object: TutorialPhase.none)
        print("[Tutorial] dismissFirstReviewPrompt: Tutorial completed and dismissed")
        
        // Invalidate profile cache to ensure fresh tutorial state is fetched
        ProfileService.shared.invalidateCurrentUserProfileCache()
        SharedDataManager.shared.invalidateProfileCache()
        
        // Non-destructive background refresh to remove tutorial content without wiping caches
        Task {
            await HomeViewCacheManager.shared.gentleRefreshAllData()
        }
        
        if let uid = AuthService.shared.session?.user.id {
            UserDefaults.standard.set(true, forKey: "first_review_completed_\(uid.uuidString)")
            // Persist to DB silently (ignore errors)
            Task.detached(priority: .background) {
                do {
                    try await SupabaseService.shared.client
                        .from("profiles")
                        .update(["first_review_completed": true])
                        .eq("id", value: uid.uuidString)
                        .execute()
                    // Clear any previous database failure flag since this update succeeded
                    UserDefaults.standard.removeObject(forKey: "db_update_failed_\(uid.uuidString)")
                } catch {
                    // Mark that database update failed so we don't override UserDefaults later
                    UserDefaults.standard.set(true, forKey: "db_update_failed_\(uid.uuidString)")
                }
            }
        }
    }
}