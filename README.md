# Snare

> Social music iOS app built with SwiftUI and Supabase for discovery, reviews, messaging, and listening activity.

![Snare branding](docs/assets/snare-branding.png)

**Live site:** [snaremusic.app](https://snaremusic.app)

**Status:** Snare is live on the Apple App Store.

**Note:** This repository is a **public portfolio mirror** of Snare. It is meant to showcase the product, architecture, and implementation work, and is **not** the primary active development repository.

## What Snare Is

Snare is a social music app for people who want their listening habits to feel more alive and communal. Instead of streaming in isolation, users can see what friends are playing, discover new music through activity and recommendations, post reactions and reviews, and participate in app-native music interactions.

## Core Product Areas

- **Social listening activity** — follow friends and see what they are listening to
- **Music discovery** — surface songs, albums, and artists through app activity and recommendation flows
- **Reviews and reactions** — share taste and commentary around tracks and albums
- **Messaging and social features** — connect directly inside the product
- **Scenarios and engagement loops** — drive recurring participation beyond passive listening
- **Profile and taste identity** — build a personal music graph over time

## Tech Stack

### iOS App
- Swift
- SwiftUI
- Combine-style reactive state management
- Xcode / Swift Package Manager

### Backend & Infra
- Supabase
- PostgreSQL
- Supabase Realtime
- Supabase Edge Functions

### Integrations
- Apple Music / MusicKit
- Spotify-related auth and data flows
- PostHog analytics / feature flags

## Architecture Overview

Snare follows an MVVM-style structure with feature-oriented folders and a service layer handling app state, backend access, media, and social features.

### Main app layers
- `Snare/Views/` — SwiftUI screens and reusable components
- `Snare/ViewModels/` — presentation state and screen-level logic
- `Snare/Models/` — domain models for profiles, songs, albums, feed items, messages, and scenarios
- `Snare/Services/` — backend access, auth, music integrations, caching, notifications, and social logic
- `supabase/functions/` — edge functions used for backend workflows
- `supabase/migrations/` — database migration history

### Notable implementation areas
- centralized shared state and caching
- social graph and feed mechanics
- music-provider integration work
- realtime updates and push-related flows
- backend edge functions for operational workflows

## Repo Structure

```text
Snare/                iOS app source
SnareTests/           unit tests
SnareUITests/         UI tests
supabase/             database migrations and edge functions
scripts/maintenance/  maintenance and migration helpers retained for reference
```

## Running the Project

### Requirements
- macOS
- Xcode
- iOS Simulator or physical iPhone
- Supabase project configuration
- local app secrets/config that are intentionally not committed in this public mirror

### Open in Xcode
```bash
open Snare.xcodeproj
```

### Build from the command line
```bash
xcodebuild -project Snare.xcodeproj -scheme Snare -sdk iphonesimulator build
```

### Run tests
```bash
xcodebuild -project Snare.xcodeproj -scheme Snare -destination 'platform=iOS Simulator,name=iPhone 16' test
```

## Why this repo exists publicly

This mirror is intended to show:
- product scope
- mobile architecture choices
- backend integration depth
- social and music-specific feature work
- the overall quality and seriousness of the implementation

Because this is a portfolio mirror, some internal development tooling, secrets, and active workflow details are intentionally omitted or simplified.

## Status

Snare should be viewed as a **showcase codebase** demonstrating the product and technical work completed, rather than the live source of truth for ongoing development.

## License

This repository is released under the MIT License. See [LICENSE](LICENSE).
