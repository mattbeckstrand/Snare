# Snare Onboarding & Chatbot Setup Guide

This guide explains how to set up the new conversational onboarding experience and chatbot feature in Snare.

## Overview

The onboarding system uses OpenAI's GPT-4 to provide a conversational onboarding experience that guides users through:

1. **Profile Setup** - Display name, bio, profile picture, website links
2. **Music Account Connection** - Apple Music or Spotify integration
3. **First Review** - Writing their first music review
4. **Music Taste** - Describing preferences for personalized recommendations

After onboarding, users can access the chatbot assistant through the new "Assistant" tab (replacing the old "Friends" tab).

## Setup Instructions

### 1. Add OpenAI API Key

Add your OpenAI API key to `Info.plist`:

```xml
<key>OPENAI_API_KEY</key>
<string>your-openai-api-key-here</string>
```

**Important**: Keep your API key secure and never commit it to version control. Consider using environment variables or secure configuration management in production.

### 2. Navigation Changes

The navigation has been updated:
- **Friends tab** → **Assistant tab** (contains the chatbot)
- **Friends content** moved to **Discover tab** as a horizontal carousel

### 3. Key Components

#### Services
- `AIService.swift` - OpenAI API integration
- `OnboardingTools.swift` - LLM tools that can update user profile, connect music accounts, etc.
- `OnboardingState.swift` - Manages onboarding progress and state

#### Views
- `ChatView.swift` - Main chat interface (used for both onboarding and post-onboarding)
- `OnboardingFlowView.swift` - Entry point for onboarding experience
- `FriendsCarouselView.swift` - Friends suggestions moved to Discover tab

#### Models
- `ChatMessage` - Represents chat messages
- `ChatResponse` - OpenAI API responses
- `AITool` - LLM function calling tools

### 4. Onboarding Flow

The onboarding uses a conversational AI that:

1. **Welcomes users** and explains Snare
2. **Guides profile setup** using `updateDisplayName`, `updateBio`, `updateWebsiteLink` tools
3. **Connects music accounts** using `connectMusicAccount` tool (triggers native connection UI)
4. **Creates first review** using `createFirstReview` tool
5. **Sets music taste** using `setMusicTaste` tool
6. **Completes onboarding** using `completeOnboarding` tool

### 5. Testing

Use `OnboardingTestView` to test the onboarding flow:

```swift
// Add to your test scenes or debug menu
OnboardingTestView()
```

This allows you to:
- Start/reset onboarding
- Test chat interface
- Check onboarding state

### 6. Customization

#### Personality & Prompts
Update the system prompts in `OnboardingState.swift` → `OnboardingStep.systemPrompt` to customize the assistant's personality and conversation flow.

#### Tools
Add new tools in `OnboardingTools.swift` by:
1. Adding the tool definition to `availableTools`
2. Implementing the execution logic in `executeTool`

#### UI Styling
The chat UI uses the existing `AppColors` and text styles. Customize `ChatView.swift` to match your design system.

## Architecture

The system follows MVVM patterns:

```
ChatView (UI)
    ↓
ChatViewModel (Business Logic)
    ↓
AIService (OpenAI API) + OnboardingTools (Actions)
    ↓
Existing Services (ProfileService, ReviewService, etc.)
```

## Security Considerations

1. **API Key Management**: Store API keys securely, not in code
2. **Input Validation**: The tools validate all inputs before executing actions
3. **User Permissions**: Tools only modify the current user's data
4. **Rate Limiting**: Consider implementing rate limiting for API calls
5. **Error Handling**: All tools have proper error handling and user feedback

## Future Enhancements

- **Conversation Memory**: Persist chat history across sessions
- **Advanced Tools**: Add tools for playlist creation, music discovery, etc.
- **Personalization**: Use conversation history to improve recommendations
- **Voice Interface**: Add speech-to-text for voice onboarding
- **Multi-language**: Support multiple languages for global users

## Troubleshooting

### Common Issues

1. **"OpenAI API key is missing"**
   - Check that `OPENAI_API_KEY` is correctly added to Info.plist
   - Verify the key is valid and has sufficient credits

2. **Tools not executing**
   - Check console logs for tool execution errors
   - Verify user is authenticated before running tools

3. **Onboarding not showing**
   - Check `hasCompletedOnboarding` UserDefaults key
   - Reset using `OnboardingTestView` for testing

### Debug Logs

The system includes extensive logging:
- `[OnboardingTools]` - Tool execution
- `[OnboardingState]` - State changes
- `[ChatViewModel]` - Conversation flow

Enable debug mode to see detailed logs in the console.