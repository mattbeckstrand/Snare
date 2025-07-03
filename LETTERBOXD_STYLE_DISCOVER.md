# Letterboxd-Style Discover Page for Snare

This implementation adds a "Popular this week" section to the Snare music app's discover page, inspired by Letterboxd's design and functionality.

## 🎯 Features Implemented

### 1. Popular This Week Section
- **Grid Layout**: 3-column grid similar to Letterboxd's movie posters
- **Popular Songs**: Shows trending songs based on listening activity
- **Visual Design**: Clean, modern cards with album artwork

### 2. Enhanced Song Detail View
Similar to Letterboxd's F1 movie detail page, each popular song now has:

#### Header Section
- Large album artwork (200x200)
- Song title, artist, and album information
- Average rating with star display
- Clean, centered layout

#### Statistics Section (Like Letterboxd's Members/Reviews/Lists)
- **Listeners**: Number of unique people who listened
- **Reviews**: Number of community reviews
- **Plays**: Total play count
- Color-coded stat cards with icons

#### Review Features
- **Add Review Button**: Quick access to write reviews
- **Community Reviews**: Display of recent user reviews
- **Rating System**: 5-star rating display
- **Review Modal**: Uses existing QuickReviewModal

### 3. Popular Song Cards
Each card displays:
- Album artwork with rounded corners
- "HOT" badge (like Letterboxd's rating badges)
- Star rating overlay in bottom-right corner
- Song title and artist
- Stats row showing listeners and review count
- Smooth press animations

### 4. Data Integration
- **Popular Song Model**: New data structure with statistics
- **Mock Data**: Fallback popular songs when no data available
- **Real Data**: Attempts to use actual listening history
- **Statistics**: Listener count, review count, average ratings

## 🎨 Design Elements

### Visual Style
- **Clean Design**: Minimalist like Letterboxd
- **Color Coding**: 
  - Blue for listeners
  - Green for reviews  
  - Orange for plays
  - Red for "HOT" badges
- **Typography**: System fonts with proper weight hierarchy
- **Spacing**: Generous padding and spacing for readability

### Interactive Elements
- **Tap Animations**: Smooth scale effects on cards
- **Navigation**: Seamless flow to detail views
- **Loading States**: Progress indicators during data fetching
- **Empty States**: Helpful messages when no data available

## 🔄 Navigation Flow

1. **Discover Page** → Shows "Popular this week" grid
2. **Tap Song Card** → Navigate to PopularSongDetailView
3. **Detail View** → Shows full song info, stats, and reviews
4. **Write Review** → Opens review modal
5. **View Reviews** → Browse community reviews

## 📱 Components Created

### New View Models
- `PopularSong`: Data model with song + statistics
- `PopularAlbum`: Similar structure for albums (placeholder)

### New Views
- `PopularSongCard`: Grid card component
- `PopularSongDetailView`: Full detail page
- `StatCard`: Reusable statistic display
- `CommunityReviewCard`: Review display component

### Enhanced Existing Views
- `DiscoverView`: Added popular section
- `DiscoverViewModel`: Added popular data fetching

## 🚀 Usage

The discover page now displays popular songs in a Letterboxd-style grid. Users can:

1. Browse popular songs in the clean grid layout
2. Tap any song to see detailed information
3. View listening statistics (like Letterboxd's view counts)
4. Read and write reviews
5. See community engagement data

## 🎵 Music App Adaptations

This implementation adapts Letterboxd's movie-focused design for music:

- **Movies → Songs**: Album artwork instead of movie posters
- **Box Office → Listening Stats**: Play counts and listener numbers
- **Film Reviews → Song Reviews**: Same review system, music context
- **Ratings → Ratings**: Same 5-star system
- **Members → Listeners**: Users who listened to the song

The result is a familiar Letterboxd-style experience perfectly adapted for music discovery and review.