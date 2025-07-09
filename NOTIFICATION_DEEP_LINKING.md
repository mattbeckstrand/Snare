# Notification Deep Linking System

## Overview

The Snare app now supports deep linking for notifications, allowing users to tap on notifications and be taken directly to the relevant content instead of just opening the app to the notification list.

## How It Works

### 1. URL Scheme Structure

The app uses the `snare://` URL scheme with the following structure:

```
snare://notification/{notification-id}?type={type}&reviewId={reviewId}&followerId={followerId}&...
```

### 2. Supported Notification Types

- **Like notifications**: Navigate to the specific review that was liked
- **Comment notifications**: Navigate to the comment thread for the review
- **Follow notifications**: Navigate to the profile of the user who followed
- **Message notifications**: Navigate to messages (when implemented)
- **Listening activity**: Navigate to activity feed

### 3. Deep Link Flow

1. **Notification Creation**: When a notification is created, it includes all necessary data for deep linking
2. **Notification Tap**: When user taps a notification, the app generates a deep link URL
3. **URL Handling**: The `DeepLinkService` parses the URL and determines the navigation destination
4. **Navigation**: The app navigates to the appropriate view (review detail, user profile, etc.)

## Implementation Details

### Core Components

#### DeepLinkService.swift
- **Purpose**: Central coordinator for all deep linking functionality
- **Key Methods**:
  - `handleURL(_:)`: Processes incoming URLs
  - `navigateToNotification(_:)`: Creates deep link from notification
  - `determineDestination(for:)`: Maps notification types to navigation destinations

#### NotificationDeepLink.swift
- **Purpose**: Represents a notification deep link
- **Features**:
  - URL generation from notification data
  - URL parsing back to notification data
  - Query parameter encoding/decoding

#### NavigationDestination.swift
- **Purpose**: Defines all possible navigation destinations
- **Types**:
  - `reviewDetail(reviewId:)`
  - `userProfile(userId:)`
  - `comments(reviewId:)`
  - `songDetail(songId:)`
  - `albumDetail(albumId:)`
  - `artistDetail(artistName:)`
  - `activityFeed`
  - `messages`

### Integration Points

#### RootView.swift
- Handles incoming URLs via `onOpenURL`
- Delegates URL processing to `DeepLinkService`

#### ContentView.swift
- Manages navigation state for deep links
- Prepares data for navigation (fetches reviews, profiles, etc.)
- Presents appropriate sheets/fullScreenCovers

#### NotificationView.swift
- Uses `DeepLinkService` instead of local navigation
- Dismisses notification view to allow deep link navigation

## URL Examples

### Like Notification
```
snare://notification/550e8400-e29b-41d4-a716-446655440000?type=like&reviewId=review-123
```

### Follow Notification
```
snare://notification/550e8400-e29b-41d4-a716-446655440001?type=follow&followerId=user-456
```

### Comment Notification
```
snare://notification/550e8400-e29b-41d4-a716-446655440002?type=comment&reviewId=review-789&commentId=comment-abc
```

## Testing

### Using the Test Interface

1. Open the app
2. Go to Settings → Deep Link Testing (Development section)
3. Tap any test button to simulate a notification deep link
4. Observe the navigation behavior

### Manual Testing

1. Generate a test URL using the test interface
2. Copy the URL
3. Paste it in Safari on your device
4. Tap the URL to open the app and test deep linking

### Console Logging

The system includes comprehensive logging:
- `🔗 [DeepLinkService]`: Deep link processing
- `🔔 [NotificationView]`: Notification interactions
- `🔗 [ContentView]`: Navigation handling

## Future Enhancements

### Planned Features

1. **Push Notification Deep Links**: Integrate with push notification payloads
2. **Universal Links**: Support for `https://snare.app` URLs
3. **Rich Preview**: Show preview content in notification
4. **Analytics**: Track deep link usage and success rates

### Implementation Notes

- Song and album detail navigation needs to be implemented based on your music services
- Message navigation will be implemented when messaging features are added
- Activity feed navigation can be enhanced to show specific activities

## Troubleshooting

### Common Issues

1. **Navigation not working**: Check console logs for parsing errors
2. **Data not loading**: Verify that review/user IDs are valid
3. **Wrong destination**: Check notification type mapping in `determineDestination`

### Debug Steps

1. Enable console logging
2. Test with the Deep Link Test interface
3. Verify URL structure matches expected format
4. Check that all required data is present in notification

## Code Structure

```
Snare/
├── Services/
│   └── DeepLinkService.swift          # Main deep linking logic
├── Views/
│   ├── RootView.swift                 # URL handling entry point
│   ├── ContentView.swift              # Navigation coordination
│   ├── NotificationView.swift         # Updated notification handling
│   └── DeepLinkTestView.swift         # Testing interface
└── Models/
    └── (NotificationData, etc.)       # Data structures
```

## Security Considerations

- All deep links are validated before processing
- User authentication is checked before navigation
- Sensitive data is not exposed in URLs
- URL parsing includes error handling for malformed URLs

## Performance Notes

- Deep link processing is asynchronous
- Data fetching happens in background before navigation
- Navigation state is managed efficiently to prevent memory leaks
- URL parsing is optimized for common notification types 