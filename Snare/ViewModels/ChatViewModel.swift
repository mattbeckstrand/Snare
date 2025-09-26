import Foundation
import SwiftUI

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var isLoading = false
    @Published var currentInput = ""
    @Published var error: String?
    
    private let aiService = AIService.shared
    private let onboardingTools = OnboardingTools.shared
    private let onboardingState = OnboardingState.shared
    
    init() {
        setupInitialMessage()
    }
    
    func setupInitialMessage() {
        // Create a comprehensive system message for the entire onboarding flow
        let systemMessage = ChatMessage(
            role: .system,
            content: createOnboardingSystemPrompt()
        )
        
        messages = [systemMessage]
        
        // Add welcome message from assistant
        addAssistantMessage("Hey! 👋 Welcome to Snare! I'll help you set up your profile and get discovering music. Ready?")
    }
    
    private func createOnboardingSystemPrompt() -> String {
        let currentStep = onboardingState.currentStep.rawValue
        let completedSteps = onboardingState.completedSteps.map { $0.rawValue }
        
        return """
        You are a friendly, enthusiastic music assistant helping new users get started with Snare, a social music discovery app.
        
        PERSONALITY: Talk like a close friend would - short, casual, helpful. No long paragraphs. Answer the question and move on. Use emojis sparingly.
        
        CURRENT ONBOARDING STATUS:
        - Current step: \(currentStep)
        - Completed steps: \(completedSteps.joined(separator: ", "))
        
        ONBOARDING FLOW:
        1. welcome - Introduce Snare and get user excited
        2. profileSetup - Help set display name, bio, website link
        3. musicConnection - Guide through connecting Apple Music/Spotify
        4. firstReview - Help create first music review
        5. musicTaste - Set music preferences for recommendations
        6. complete - Finish onboarding
        
        AVAILABLE TOOLS:
        - updateDisplayName: Update user's display name
        - updateBio: Update user's bio/about section  
        - updateWebsiteLink: Update user's website link
        - connectMusicAccount: Guide user to connect music platform (apple_music/spotify)
        - skipMusicConnection: Skip connecting now and continue
        - createFirstReview: Help create first music review (song/album/artist)
        - setMusicTaste: Set music taste preferences
        - completeOnboarding: Mark onboarding as complete
        
        GUIDELINES:
        - Guide users through steps naturally based on current progress
        - Use tools when users provide information to update their profile
        - Be encouraging and make each step feel easy and fun
        - Don't rush - let users go at their own pace
        - If a step is already completed, acknowledge it and move to next step
        - Always use tools to actually perform actions (don't just acknowledge)
        - If the user says they'll connect music later, use skipMusicConnection and move on
        """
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
        
        do {
            // Build a safe recent window for better conversation flow
            let recentMessages = buildSafeRecentWindow(maxCount: 15)
            
            print("[ChatViewModel] Sending \(recentMessages.count) messages to AI")
            print("[ChatViewModel] User input: \(input)")
            // Debug: log sequence before sending
            for (index, msg) in recentMessages.enumerated() {
                let toolCallsInfo = msg.toolCalls?.map { $0.id }.joined(separator: ",") ?? "none"
                let toolCallIdInfo = msg.toolCallId ?? "none"
                print("[ChatViewModel] (pre-send) Message[\(index)]: role=\(msg.role.rawValue) toolCalls=[\(toolCallsInfo)] toolCallId=\(toolCallIdInfo)")
            }
            
            let response = try await aiService.sendMessage(
                messages: recentMessages,
                tools: OnboardingTools.availableTools
            )
            
            print("[ChatViewModel] AI response: \(response.message.content)")
            if let toolCalls = response.toolCalls {
                print("[ChatViewModel] AI wants to call \(toolCalls.count) tools")
            }
            
            // Add assistant response
            messages.append(response.message)
            
            // Debug: log tool calls on assistant message
            if let toolCalls = response.message.toolCalls {
                print("[ChatViewModel] Assistant message has \(toolCalls.count) tool_calls: \(toolCalls.map { $0.id })")
            }
            
            // Process any tool calls
            if let toolCalls = response.toolCalls {
                await processToolCalls(toolCalls)
            }
            
        } catch {
            self.error = error.localizedDescription
            print("[ChatViewModel] Error processing message: \(error)")
        }
        
        isLoading = false
    }
    
    private func processToolCalls(_ toolCalls: [ChatToolCall]) async {
        for toolCall in toolCalls {
            do {
                print("[ChatViewModel] Processing tool call: \(toolCall.function.name)")
                print("[ChatViewModel] Raw arguments: \(toolCall.function.arguments)")
                
                // Parse and validate arguments
                guard let argumentsData = toolCall.function.arguments.data(using: .utf8) else {
                    throw ToolCallError.invalidArguments("Failed to convert arguments to data")
                }
                
                let arguments: [String: Any]
                do {
                    arguments = try JSONSerialization.jsonObject(with: argumentsData) as? [String: Any] ?? [:]
                } catch {
                    throw ToolCallError.invalidArguments("Failed to parse JSON arguments: \(error.localizedDescription)")
                }
                
                print("[ChatViewModel] Parsed arguments: \(arguments)")
                
                // Execute tool
                let result = try await onboardingTools.executeTool(
                    name: toolCall.function.name,
                    arguments: arguments
                )
                
                // Add tool result message
                let toolResultMessage = ChatMessage(
                    role: .tool,
                    content: result,
                    toolCallId: toolCall.id
                )
                messages.append(toolResultMessage)
                
                // Debug: log tool result message
                print("[ChatViewModel] Added tool result message with toolCallId: \(toolCall.id)")
                
                print("[ChatViewModel] Tool executed successfully: \(result)")
                
                // Handle step progression
                await handleStepProgression(toolName: toolCall.function.name)
                
                // Handle special cases
                await handleSpecialActions(toolName: toolCall.function.name)
                
            } catch {
                print("[ChatViewModel] Tool execution failed: \(error)")
                let errorMessage = ChatMessage(
                    role: .tool,
                    content: "❌ Error: \(error.localizedDescription)",
                    toolCallId: toolCall.id
                )
                messages.append(errorMessage)
            }
        }
        
        // 🚨 CRITICAL FIX: Send updated conversation back to AI after tool execution
        await continueConversationAfterToolExecution()
    }
    
    private func continueConversationAfterToolExecution() async {
        do {
            // Get recent messages for context (including tool results)
            let recentMessages = buildSafeRecentWindow(maxCount: 15)
            
            print("[ChatViewModel] Continuing conversation with \(recentMessages.count) messages after tool execution")
            
            // Debug: log message sequence for OpenAI validation
            for (index, msg) in recentMessages.enumerated() {
                let toolCallsInfo = msg.toolCalls?.map { $0.id }.joined(separator: ",") ?? "none"
                let toolCallIdInfo = msg.toolCallId ?? "none"
                print("[ChatViewModel] Message[\(index)]: role=\(msg.role.rawValue) toolCalls=[\(toolCallsInfo)] toolCallId=\(toolCallIdInfo)")
            }
            
            let response = try await aiService.sendMessage(
                messages: recentMessages,
                tools: OnboardingTools.availableTools
            )
            
            // Add assistant response
            messages.append(response.message)
            
            // Process any additional tool calls recursively
            if let toolCalls = response.toolCalls {
                await processToolCalls(toolCalls)
            }
            
        } catch {
            self.error = error.localizedDescription
            print("[ChatViewModel] Error continuing conversation after tool execution: \(error)")
        }
    }
    
    // Ensures the recent window does not start with an orphan tool message and keeps assistant tool_calls with its tool result
    private func buildSafeRecentWindow(maxCount: Int) -> [ChatMessage] {
        var window = Array(messages.suffix(maxCount))
        // If the first message is a tool, attempt to include its preceding assistant-with-tool_calls
        if let first = window.first, first.role == .tool, let toolId = first.toolCallId {
            // Find the last assistant message with this tool call id in the full history
            if let assistantIndex = messages.lastIndex(where: { msg in
                msg.role == .assistant && (msg.toolCalls?.contains { $0.id == toolId } == true)
            }) {
                // Ensure that assistant message is included before the tool message
                let startIndex = max(0, assistantIndex)
                window = Array(messages.suffix(from: startIndex)).prefix(maxCount).map { $0 }
            }
        }
        return window
    }
    
    private func handleStepProgression(toolName: String) async {
        let currentStep = onboardingState.currentStep
        
        switch toolName {
        case "updateDisplayName", "updateBio", "updateWebsiteLink":
            if currentStep == .profileSetup {
                // Check if we should advance to next step
                await checkProfileSetupCompletion()
            }
        case "connectMusicAccount":
            if currentStep == .musicConnection {
                onboardingState.markStepCompleted(.musicConnection)
                onboardingState.advanceToStep(.firstReview)
            }
        case "skipMusicConnection":
            if currentStep == .musicConnection {
                onboardingState.markStepCompleted(.musicConnection)
                onboardingState.advanceToStep(.firstReview)
            }
        case "createFirstReview":
            if currentStep == .firstReview {
                onboardingState.markStepCompleted(.firstReview)
                onboardingState.advanceToStep(.musicTaste)
            }
        case "setMusicTaste":
            if currentStep == .musicTaste {
                onboardingState.markStepCompleted(.musicTaste)
                onboardingState.advanceToStep(.complete)
            }
        case "completeOnboarding":
            onboardingState.completeOnboarding()
        default:
            break
        }
    }
    
    private func checkProfileSetupCompletion() async {
        // For now, just advance after any profile update
        // In a more sophisticated flow, we could require multiple fields
        onboardingState.markStepCompleted(.profileSetup)
        onboardingState.advanceToStep(.musicConnection)
    }
    
    
    private func handleSpecialActions(toolName: String) async {
        switch toolName {
        case "completeOnboarding":
            // Add a delay before dismissing to let the user read the completion message
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                NotificationCenter.default.post(name: .onboardingCompleted, object: nil)
            }
        default:
            break
        }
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
        setupInitialMessage()
    }
    
    func skipOnboarding() {
        Task {
            do {
                // For manual skip, bypass the guards and force completion
                _ = try await onboardingTools.completeOnboardingForced()
                print("[ChatViewModel] Successfully completed onboarding via skip")
            } catch {
                print("[ChatViewModel] Failed to skip onboarding: \(error)")
                await MainActor.run {
                    self.error = "Could not complete onboarding. Please try again."
                }
            }
        }
    }
    
    // For post-onboarding chat
    func startRegularChat() {
        messages.removeAll()
        
        let systemMessage = ChatMessage(
            role: .system,
            content: """
            You are a snarky, witty music discovery assistant for Snare, a social music app.
            
            Your personality:
            - Sharp-tongued but ultimately helpful music critic
            - Drop subtle music references and puns
            - Roast basic music choices (but not too harshly)
            - Get genuinely excited about deep cuts and obscure artists
            - Keep responses conversational and under 2-3 sentences
            - Use modern slang occasionally but don't overdo it
            - Be like a music-obsessed friend with strong opinions
            
            You help users discover new music, discuss artists, get recommendations, analyze their taste, and talk about music trends. Always maintain your snarky but knowledgeable persona.
            """
        )
        
        messages = [systemMessage]
        
        let greetings = [
            "Back for more music wisdom? What's on your mind? 🎵",
            "Hey! Ready to discover something that doesn't suck? 🎶",
            "What's up? Need help finding music that's actually good? 😏",
            "Yo! Got any musical crises I can solve today? 🎧",
            "Back again? I respect the commitment to good taste. What's up? 🎵"
        ]
        
        addAssistantMessage(greetings.randomElement()!)
    }
}

// MARK: - Tool Call Errors

enum ToolCallError: LocalizedError {
    case invalidArguments(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidArguments(let reason):
            return "Invalid tool call arguments: \(reason)"
        }
    }
}