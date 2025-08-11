import Foundation
import Supabase
import SwiftUI

extension HomeViewModel {
    /// Call when user explicitly dismisses the first-review prompt.
    func advanceTutorial() {
        let oldPhase = tutorialPhase

        switch tutorialPhase {
        case .feedIntro:
            tutorialPhase = .carouselIntro
        case .carouselIntro:
            tutorialPhase = .plusIntro
        case .plusIntro:
            // If the user is platformless, this is the final step.
            if !MusicServiceManager.shared.hasAnyConnection {
                dismissFirstReviewPrompt()
            } else {
                tutorialPhase = .songIntro
            }
        case .songIntro:
            // Final phase - dismiss the tutorial completely
            dismissFirstReviewPrompt()
        default:
            break
        }
    }
    
    func dismissFirstReviewPrompt() {
        self.showFirstReviewPrompt = false
        self.tutorialPhase = .none
        
        // Invalidate profile cache to ensure fresh tutorial state is fetched
        ProfileService.shared.invalidateCurrentUserProfileCache()
        SharedDataManager.shared.invalidateProfileCache()
        
        // Force cache refresh to remove tutorial content immediately
        Task {
            await HomeViewCacheManager.shared.forceRefreshAllData()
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