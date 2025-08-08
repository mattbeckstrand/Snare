# App Store Screenshot Guide for Snare

## Required Simulators & Dimensions

### iPhone 6.5" Display (iPhone 11 Pro Max)
- **Simulator**: iPhone 11 Pro Max (ID: 62F13BE3-747A-488C-B456-A905234235E3)
- **Resolution**: 1242 x 2688 px
- **Aspect Ratio**: 9:19.5

### iPhone 6.7" Display (iPhone 14 Pro Max)
- **Simulator**: iPhone 14 Pro Max (ID: 8511A330-3765-49DC-97A6-D8C635BBB3F6)
- **Resolution**: 1290 x 2796 px
- **Aspect Ratio**: 9:19.5

### iPhone 6.9" Display (iPhone 15 Pro Max)
- **Simulator**: iPhone 15 Pro Max (ID: A7ED178A-E6E9-4EE7-AA89-C8ABF2E4F16F)
- **Resolution**: 1320 x 2868 px
- **Aspect Ratio**: 9:19.5

## How to Take Screenshots

### Method 1: Using Xcode Simulator
1. **Open Xcode** and run your Snare app
2. **Select the correct simulator**:
   - For 6.5": iPhone 11 Pro Max
   - For 6.7": iPhone 14 Pro Max
   - For 6.9": iPhone 15 Pro Max
3. **Navigate to the screen** you want to capture
4. **Take screenshot**: `Cmd + S` (saves to Desktop by default)

### Method 2: Using Simulator App Directly
1. **Open Simulator** app
2. **Select Device** → **iPhone 11 Pro Max**, **iPhone 14 Pro Max**, or **iPhone 15 Pro Max**
3. **Install and run your app**
4. **Take screenshot**: `Cmd + S`

## Required Screenshots (5 total)

### 1. Welcome/Onboarding Screen
- **Content**: App logo, "Welcome to Snare!" message
- **Purpose**: Introduce app branding
- **Key Elements**: Clean, welcoming interface

### 2. Home Feed with Music Activity
- **Content**: Friends' listening activity, music cards, recent plays
- **Purpose**: Show core social music features
- **Key Elements**: Music cards, user avatars, activity feed

### 3. Profile Page with Listening Stats
- **Content**: User profile, listening statistics, taste profile
- **Purpose**: Demonstrate personalization
- **Key Elements**: Stats charts, listening history, profile info

### 4. Music Discovery Page
- **Content**: Trending songs, new releases, discovery features
- **Purpose**: Highlight music discovery
- **Key Elements**: Album artwork, song lists, discovery UI

### 5. Social Features (Reviews/Comments)
- **Content**: Music reviews, comments, social interactions
- **Purpose**: Show community features
- **Key Elements**: Review cards, comments, social interactions

## Screenshot Best Practices

✅ **Use real content** - no placeholder text
✅ **Show best features** clearly and prominently
✅ **Keep UI clean** and uncluttered
✅ **Highlight unique value** proposition
✅ **Use consistent styling** across all screenshots
✅ **Ensure text is readable** at small sizes
✅ **Show the app in action** with real data

## File Organization

### Recommended File Naming:
```
snare-6.5-inch-1-welcome.png
snare-6.5-inch-2-home-feed.png
snare-6.5-inch-3-profile.png
snare-6.5-inch-4-discovery.png
snare-6.5-inch-5-social.png

snare-6.7-inch-1-welcome.png
snare-6.7-inch-2-home-feed.png
snare-6.7-inch-3-profile.png
snare-6.7-inch-4-discovery.png
snare-6.7-inch-5-social.png

snare-6.9-inch-1-welcome.png
snare-6.9-inch-2-home-feed.png
snare-6.9-inch-3-profile.png
snare-6.9-inch-4-discovery.png
snare-6.9-inch-5-social.png
```

## Quick Commands

### Start iPhone 11 Pro Max Simulator (6.5"):
```bash
xcrun simctl boot 62F13BE3-747A-488C-B456-A905234235E3
open -a Simulator
```

### Start iPhone 14 Pro Max Simulator (6.7"):
```bash
xcrun simctl boot 8511A330-3765-49DC-97A6-D8C635BBB3F6
open -a Simulator
```

### Start iPhone 15 Pro Max Simulator (6.9"):
```bash
xcrun simctl boot A7ED178A-E6E9-4EE7-AA89-C8ABF2E4F16F
open -a Simulator
```

### Take Screenshot from Command Line:
```bash
xcrun simctl io booted screenshot ~/Desktop/screenshot.png
```

## Upload to App Store Connect

1. **Go to App Store Connect** → Your App → App Store → Screenshots
2. **Select iPhone 6.5" Display** tab
3. **Drag and drop** your 1242 x 2688 px screenshots
4. **Select iPhone 6.7" Display** tab
5. **Drag and drop** your 1290 x 2796 px screenshots
6. **Select iPhone 6.9" Display** tab  
7. **Drag and drop** your 1320 x 2868 px screenshots
8. **Add descriptive text** for each screenshot

## Troubleshooting

### If screenshots are wrong size:
- Use Preview app to resize: Tools → Adjust Size
- Set exact dimensions (1242 x 2688, 1290 x 2796, or 1320 x 2868)
- Maintain aspect ratio

### If simulator won't start:
```bash
xcrun simctl shutdown all
xcrun simctl boot [DEVICE_ID]
```

### If app won't install:
- Clean build folder in Xcode: Product → Clean Build Folder
- Rebuild and run 