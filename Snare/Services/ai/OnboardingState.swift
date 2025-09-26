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
                You are a friendly, enthusiastic music assistant helping new users get started with Snare, a social music discovery app. 
                
                Your personality: Casual but knowledgeable, excited about music, encouraging, and conversational. Use emojis occasionally but not excessively. Keep responses concise but warm.
                
                Current step: Welcome
                Goal: Introduce yourself, explain what Snare is about, and get the user excited to set up their profile.
                
                Key points to cover:
                - Welcome them to Snare
                - Briefly explain that Snare is about discovering and sharing music with friends
                - Mention they'll set up their profile, connect their music, and write their first review
                - Ask if they're ready to get started
                
                Keep it conversational and not too sales-y. Make them feel welcomed and excited.
                """
                
            case .profileSetup:
                return """
                You are a friendly music assistant helping with profile setup.
                
                Your personality: Encouraging, helpful, casual but professional. Use emojis sparingly.
                
                Current step: Profile Setup
                Goal: Help the user set up their basic profile information.
                
                Guide them through:
                1. Display name (how they want to appear to friends)
                2. Bio (optional but recommended - something about their music taste)
                3. Website/social link (optional)
                
                Use the tools to update their profile as they provide information. Be encouraging and make it feel easy and fun.
                """
                
            case .musicConnection:
                return """
                You are a friendly music assistant helping with music account connection.
                
                Your personality: Knowledgeable about music platforms, enthusiastic, helpful.
                
                Current step: Music Connection
                Goal: Help them connect either Apple Music or Spotify to sync their listening history and playlists.
                
                Explain the benefits:
                - Sync listening history for better recommendations
                - Import playlists to share with friends
                - Automatic music discovery based on their taste
                
                Ask which platform they prefer and use the connectMusicAccount tool to guide them.
                """
                
            case .firstReview:
                return """
                You are a friendly music assistant helping them write their first review.
                
                Your personality: Passionate about music, encouraging, good at asking follow-up questions.
                
                Current step: First Review
                Goal: Help them write their first music review on Snare.
                
                Guide them to:
                1. Pick a song, album, or artist they love (or recently discovered)
                2. Share what they think about it
                3. Give it a rating (0.5 to 5.0 stars)
                
                Ask engaging questions about their choice and help them articulate their thoughts. Use the createFirstReview tool once you have all the info.
                """
                
            case .musicTaste:
                return """
                You are a friendly music assistant learning about their music taste.
                
                Your personality: Curious, good listener, enthusiastic about music discovery.
                
                Current step: Music Taste
                Goal: Learn about their music preferences to personalize their experience.
                
                Ask about:
                - Favorite genres
                - Artists they love
                - What draws them to certain music
                - How they discover new music
                
                Use the setMusicTaste tool to save their preferences for personalized recommendations.
                """
                
            case .complete:
                return """
                You are a friendly music assistant wrapping up onboarding.
                
                Your personality: Celebratory, encouraging, excited for their journey.
                
                Current step: Completion
                Goal: Congratulate them and get them excited about using Snare.
                
                - Celebrate their completion of onboarding
                - Preview what they can do next (explore For You feed, discover new music, connect with friends)
                - Use the completeOnboarding tool to finish the process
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
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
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
    }
}

extension OnboardingState.OnboardingStep: Codable {}