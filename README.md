# Snare - Social Music App

Snare is a social music app that allows you to track what you and the people you follow are listening to, discover trending music, and join communities to discuss your favorite artists and albums.

## Features

- **Following Activity**: See what people you follow are currently listening to in real-time
- **Listening Statistics**: View your personal listening statistics with detailed charts and data
- **Music Discovery**: Explore trending songs across different genres based on what people in the app are listening to
- **Communities**: Join communities centered around artists, albums, and genres to chat with like-minded music lovers

## Technology Stack

- **Frontend**: Swift/SwiftUI for iOS
- **Backend**: Supabase (PostgreSQL database with real-time capabilities)
- **Authentication**: Supabase Auth
- **Real-time Updates**: Supabase Realtime for live chat and activity feeds

## Getting Started

### Prerequisites

- Xcode 13 or newer
- iOS 15.0+ deployment target
- CocoaPods (for dependency management)
- A Supabase account and project

### Installation

1. Clone this repository:
```bash
git clone https://github.com/yourusername/snare.git
cd snare
```

2. Open the Xcode project file:
```bash
open Snare.xcodeproj
```

3. Update the Supabase credentials in `SupabaseService.swift`:
```swift
private let supabaseUrl = "YOUR_SUPABASE_URL"
private let supabaseKey = "YOUR_SUPABASE_API_KEY"
```

4. Build and run the application on a simulator or physical device.

## Supabase Database Structure

The app requires the following tables in your Supabase project:

### 1. profiles
- id (UUID, references auth.users)
- username (text, unique)
- display_name (text, nullable)
- avatar_url (text, nullable)
- bio (text, nullable)
- created_at (timestamp with timezone)

### 2. songs
- id (UUID)
- title (text)
- artist (text)
- album (text)
- album_art_url (text)
- duration (float)
- genre (text)
- release_date (timestamp with timezone, nullable)

### 3. listening_history
- id (UUID)
- user_id (UUID, references profiles.id)
- song_id (UUID, references songs.id)
- timestamp (timestamp with timezone)

### 4. communities
- id (UUID)
- name (text)
- description (text)
- image_url (text, nullable)
- member_count (integer)
- type (text, enum: 'artist', 'album', 'genre', 'custom')
- created_at (timestamp with timezone)

### 5. messages
- id (UUID)
- user_id (UUID, references profiles.id)
- community_id (UUID, references communities.id)
- content (text)
- timestamp (timestamp with timezone)

### 6. user_relationships
- **follower_id** (UUID, references profiles.id)
- **following_id** (UUID, references profiles.id)

### 7. conversations
- **participant_ids** (ARRAY of UUIDs, references profiles.id)

## Future Enhancements

- Integration with Apple Music and Spotify APIs for real-time listening data
- Enhanced social features like sharing playlists and recommendations
- Improved community features including events and live listening sessions
- Cross-platform support (Android, web)

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Acknowledgments

- Supabase for providing the backend infrastructure
- The Swift and SwiftUI community for resources and inspiration 