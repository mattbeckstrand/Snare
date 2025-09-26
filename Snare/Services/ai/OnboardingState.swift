import Foundation
import SwiftUI

@MainActor
class OnboardingState: ObservableObject {
    static let shared = OnboardingState()
    
    @Published var currentStep: OnboardingStep = .welcome
    @Published var isActive: Bool = false
    @Published var completedSteps: Set<OnboardingStep> = []
    
    // Profile setup state
    @Published var hasSetDisplayName: Bool = false
    @Published var hasSetBio: Bool = false
    @Published var hasSetProfilePicture: Bool = false
    @Published var hasSetWebsiteLink: Bool = false
    
    // Music connection state
    @Published var hasConnectedMusicAccount: Bool = false
    @Published var connectedPlatforms: [String] = []
    @Published var didSkipMusicConnection: Bool = false
    
    // Review state
    @Published var hasCreatedFirstReview: Bool = false
    
    // Music taste state
    @Published var hasSetMusicTaste: Bool = false
    
    private init() {
        loadOnboardingState()
    }
    
    enum OnboardingStep: String, CaseIterable {
        case welcome = "welcome"
        case profileSetup = "profile_setup"
        case musicConnection = "music_connection"
        case firstReview = "first_review"
        case musicTaste = "music_taste"
        case complete = "complete"
        
        var title: String {
            switch self {
            case .welcome:
                return "Welcome to Snare"
            case .profileSetup:
                return "Let's set up your profile"
            case .musicConnection:
                return "Connect your music"
            case .firstReview:
                return "Write your first review"
            case .musicTaste:
                return "Tell us about your taste"
            case .complete:
                return "You're all set!"
            }
        }
        
        var systemPrompt: String {
            switch self {
            case .welcome:
                return """
                Talk like a friendly music buddy. Keep it short and casual. 
                
                Just help them get started with setting up their profile. Don't over-explain - ask what they need help with.
                """
                
            case .profileSetup:
                return """
                Help them set up their profile. Keep responses short.
                
                Ask for their display name, bio, or website link. Use the tools when they give you info.
                """
                
            case .musicConnection:
                return """
                Help them connect Apple Music or Spotify. Keep it simple.
                
                Ask which one they use and use the connectMusicAccount tool.
                """
                
            case .firstReview:
                return """
                Help them write their first review. Keep it casual.
                
                Ask what song/album/artist they want to review, what they think about it, and rate it 0.5-5 stars. Use createFirstReview tool when ready.
                """
                
            case .musicTaste:
                return """
                Ask about their music taste. Keep questions simple.
                
                Find out their favorite genres, artists, what they're into. Use setMusicTaste tool to save it.
                """
                
            case .complete:
                return """
                Wrap up onboarding. Keep it short and positive.
                
                Congrats them and use completeOnboarding tool to finish.
                """
            }
        }
    }
    
    func advanceToStep(_ step: OnboardingStep) {
        completedSteps.insert(currentStep)
        currentStep = step
        saveOnboardingState()
        
        print("[OnboardingState] Advanced to step: \(step.rawValue)")
    }
    
    func markStepCompleted(_ step: OnboardingStep) {
        completedSteps.insert(step)
        saveOnboardingState()
        
        // Update specific flags
        switch step {
        case .profileSetup:
            hasSetDisplayName = true
        case .musicConnection:
            hasConnectedMusicAccount = true
        case .firstReview:
            hasCreatedFirstReview = true
        case .musicTaste:
            hasSetMusicTaste = true
        default:
            break
        }
    }
    
    func startOnboarding() {
        isActive = true
        currentStep = .welcome
        completedSteps.removeAll()
        saveOnboardingState()
    }
    
    func completeOnboarding() {
        isActive = false
        currentStep = .complete
        let wasCompleted = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        if !wasCompleted {
            print("[OnboardingState] Marking onboarding complete locally - was: \(wasCompleted), now: true")
            UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
        }
        saveOnboardingState()
    }
    
    var isOnboardingComplete: Bool {
        return UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
    }
    
    var progress: Double {
        let totalSteps = OnboardingStep.allCases.count
        let completed = completedSteps.count
        return Double(completed) / Double(totalSteps)
    }
    
    private func saveOnboardingState() {
        let encoder = JSONEncoder()
        if let encoded = try? encoder.encode(Array(completedSteps.map { $0.rawValue })) {
            UserDefaults.standard.set(encoded, forKey: "onboarding_completed_steps")
        }
        UserDefaults.standard.set(currentStep.rawValue, forKey: "onboarding_current_step")
        UserDefaults.standard.set(isActive, forKey: "onboarding_is_active")
        UserDefaults.standard.set(didSkipMusicConnection, forKey: "didSkipMusicConnection")
    }
    
    private func loadOnboardingState() {
        isActive = UserDefaults.standard.bool(forKey: "onboarding_is_active")
        
        if let currentStepRaw = UserDefaults.standard.string(forKey: "onboarding_current_step"),
           let step = OnboardingStep(rawValue: currentStepRaw) {
            currentStep = step
        }
        
        if let data = UserDefaults.standard.data(forKey: "onboarding_completed_steps"),
           let steps = try? JSONDecoder().decode([String].self, from: data) {
            completedSteps = Set(steps.compactMap { OnboardingStep(rawValue: $0) })
        }
        
        // Load individual flags
        hasConnectedMusicAccount = completedSteps.contains(.musicConnection)
        hasCreatedFirstReview = completedSteps.contains(.firstReview)
        hasSetMusicTaste = completedSteps.contains(.musicTaste)
        didSkipMusicConnection = UserDefaults.standard.bool(forKey: "didSkipMusicConnection")
    }
}

extension OnboardingState.OnboardingStep: Codable {}