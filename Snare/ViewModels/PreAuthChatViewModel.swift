import Foundation
import SwiftUI

@MainActor
class PreAuthChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var isLoading = false
    @Published var currentInput = ""
    @Published var error: String?
    @Published var showSignInOptions = false
    
    private let aiService = AIService.shared
    private let onboardingState = PreAuthOnboardingState.shared
    private let script = OnboardingScriptManager.shared.getScript()
    private var currentStep: ConversationStep?
    
    init() {
        setupInitialMessage()
    }
    
    func setupInitialMessage() {
        // Create system message with snarky personality
        let systemMessage = ChatMessage(
            role: .system,
            content: script.personality.systemPrompt
        )
        
        messages = [systemMessage]
        
        // Add bot's greeting
        addAssistantMessage(script.personality.greeting)
        
        // Set the first step but don't immediately ask the question
        // Wait for user interaction first
        if let firstStep = script.conversation.steps.first {
            currentStep = firstStep
        }
    }
    
    func sendMessage() {
        guard !currentInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        let userMessage = ChatMessage(role: .user, content: currentInput)
        messages.append(userMessage)
        
        let input = currentInput
        currentInput = ""
        
        Task {
            await processMessage(input)
        }
    }
    
    private func processMessage(_ input: String) async {
        isLoading = true
        error = nil
        
        // Store user response
        if let step = currentStep {
            onboardingState.updateUserResponse(stepId: step.id, response: input)
        }
        
        do {
            // Build conversation context for AI
            let recentMessages = buildConversationContext()
            
            print("[PreAuthChatViewModel] Sending \(recentMessages.count) messages to AI")
            print("[PreAuthChatViewModel] User input: \(input)")
            
            let response = try await aiService.sendMessage(
                messages: recentMessages,
                tools: [] // No tools needed for pre-auth onboarding
            )
            
            print("[PreAuthChatViewModel] AI response: \(response.message.content)")
            
            // Add assistant response
            messages.append(response.message)
            
            // Handle conversation flow
            await handleConversationFlow(userInput: input)
            
        } catch {
            self.error = error.localizedDescription
            print("[PreAuthChatViewModel] Error processing message: \(error)")
        }
        
        isLoading = false
    }
    
    // Tracks if we're waiting for a follow-up response
    @Published var awaitingFollowUpResponse = false
    private var pendingFollowUpQuestions: [String] = []
    
    private func handleConversationFlow(userInput: String) async {
        guard let step = currentStep else { 
            // If no current step, start the conversation
            if let firstStep = script.conversation.steps.first {
                currentStep = firstStep
                await MainActor.run {
                    addAssistantMessage(firstStep.question)
                }
            }
            return 
        }
        
        // Add a natural pause for better conversation flow
        try? await Task.sleep(nanoseconds: 800_000_000) // 0.8 seconds
        
        // Determine response tone based on user input
        let responseTone = determineResponseTone(userInput: userInput, stepId: step.id)
        
        // Add an appropriate transition comment based on tone
        let transition = getTransition(for: responseTone)
        await MainActor.run {
            addAssistantMessage(transition)
        }
        
        // Check if we should ask a follow-up question first
        if !awaitingFollowUpResponse && step.followUpQuestions != nil && !step.followUpQuestions!.isEmpty {
            // 30% chance to ask a follow-up question for more natural conversation
            if Int.random(in: 1...10) <= 3, let followUpQuestions = step.followUpQuestions {
                await MainActor.run {
                    awaitingFollowUpResponse = true
                    pendingFollowUpQuestions = followUpQuestions
                }
                
                // Small pause before follow-up
                try? await Task.sleep(nanoseconds: 1_000_000_000) // 1.0 seconds
                
                let randomFollowUp = followUpQuestions.randomElement() ?? followUpQuestions[0]
                await MainActor.run {
                    addAssistantMessage(randomFollowUp)
                }
                return
            }
        }
        
        // Reset follow-up state if we were waiting for one
        if awaitingFollowUpResponse {
            await MainActor.run {
                awaitingFollowUpResponse = false
                pendingFollowUpQuestions = []
            }
        }
        
        // Small pause before moving to next question
        try? await Task.sleep(nanoseconds: 1_200_000_000) // 1.2 seconds
        
        // Move to next step or complete conversation
        if let nextStepId = step.nextStepId,
           let nextStep = script.conversation.steps.first(where: { $0.id == nextStepId }) {
            currentStep = nextStep
            
            await MainActor.run {
                addAssistantMessage(nextStep.question)
            }
        } else {
            // Conversation complete - show sign-in prompt
            await MainActor.run {
                completeConversation()
            }
        }
    }
    
    private func determineResponseTone(userInput: String, stepId: String) -> String {
        let input = userInput.lowercased()
        
        // Check for basic/mainstream choices that might get sarcastic responses
        let basicChoices = ["taylor swift", "drake", "ed sheeran", "ariana grande", "post malone"]
        let overlyPopularChoices = ["the beatles", "queen", "led zeppelin"] // Classic but predictable
        
        switch stepId {
        case "favorite_artist":
            if basicChoices.contains(where: { input.contains($0) }) {
                return "sarcastic"
            } else if overlyPopularChoices.contains(where: { input.contains($0) }) {
                return "neutral"
            } else {
                return "positive"
            }
        case "least_favorite_genre":
            // Common genre hates get neutral response, unusual ones get positive
            if input.contains("country") || input.contains("pop") || input.contains("rap") {
                return "neutral"
            } else {
                return "positive"
            }
        case "underrated_artist":
            // Always positive for underrated picks
            return "positive"
        default:
            return "neutral"
        }
    }
    
    private func getTransition(for tone: String) -> String {
        // Try to load transitions from JSON, fallback to defaults
        if let jsonPath = Bundle.main.path(forResource: "onboarding_script", ofType: "json"),
           let data = try? Data(contentsOf: URL(fileURLWithPath: jsonPath)),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let transitions = json["transitions"] as? [String: [String]],
           let toneTransitions = transitions[tone] as? [String] {
            return toneTransitions.randomElement() ?? "Got it, moving on..."
        }
        
        // Fallback transitions
        switch tone {
        case "positive":
            return ["Nice choice!", "Good taste detected.", "I can respect that."].randomElement()!
        case "sarcastic":
            return ["Bold choice...", "Well, everyone's entitled to their opinion...", "Okay, we'll work with that..."].randomElement()!
        default:
            return ["Got it, next question...", "Fair enough. Moving on...", "Noted. Next up:"].randomElement()!
        }
    }
    
    private func completeConversation() {
        currentStep = nil
        
        // Add completion message
        addAssistantMessage(script.personality.completionMessage)
        
        // Show sign-in prompt after a delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            self.addAssistantMessage(self.script.personality.signInPrompt)
            self.showSignInOptions = true
        }
    }
    
    private func buildConversationContext() -> [ChatMessage] {
        // Include system message and recent conversation
        let recentUserMessages = messages.filter { $0.role != .system }.suffix(10)
        return [messages.first!] + Array(recentUserMessages) // System message + recent chat
    }
    
    private func addAssistantMessage(_ content: String) {
        let message = ChatMessage(role: .assistant, content: content)
        messages.append(message)
    }
    
    // MARK: - Public Methods
    
    func resetChat() {
        messages.removeAll()
        currentInput = ""
        error = nil
        showSignInOptions = false
        awaitingFollowUpResponse = false
        pendingFollowUpQuestions = []
        onboardingState.resetOnboarding()
        setupInitialMessage()
    }
    
    func skipOnboarding() {
        onboardingState.completePreAuthOnboarding()
        showSignInOptions = true
    }
    
    func completeOnboarding() {
        onboardingState.completePreAuthOnboarding()
    }
    
    func getCurrentStep() -> ConversationStep? {
        return currentStep
    }
    
    func getQuickReplies() -> [String]? {
        return currentStep?.quickReplies
    }

    
    /// Add a message after authentication for continuing the onboarding flow
    func addPostAuthMessage(_ content: String) {
        let message = ChatMessage(role: .assistant, content: content)
        messages.append(message)
    }
}
