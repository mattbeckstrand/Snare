# Developer Setup Guide

## Multiple Developer Configuration

This project supports multiple developers working with different Apple Developer accounts. Here's how to set up your local environment:

### Option 1: Using .xcconfig Files (Recommended)

1. **Copy the template file:**
   ```bash
   cp Configurations/LocalConfig.xcconfig.template Configurations/LocalConfig.xcconfig
   ```

2. **Edit `Configurations/LocalConfig.xcconfig` with your details:**
   ```
   DEVELOPMENT_TEAM = YOUR_TEAM_ID_HERE
   PRODUCT_BUNDLE_IDENTIFIER = com.yourname.snare
   ```

3. **Find your Team ID:**
   - Open Xcode
   - Go to Xcode → Preferences → Accounts
   - Select your Apple ID
   - Your Team ID is shown next to your team name

4. **Configure Xcode Project (One-time setup):**
   - Open `Snare.xcodeproj`
   - Select the project (blue Snare icon)
   - Go to Info tab
   - Under "Configurations", set:
     - Debug: `Configurations/Debug`
     - Release: `Configurations/Release`

### Option 2: Different Bundle Identifiers

Each developer can use a different bundle identifier:
- Jack: `com.jackqcook.snare`
- Friend: `com.friendname.snare` 

This allows both to run on the same device simultaneously.

### Option 3: Xcode Schemes

Create personal schemes:
1. Product → Scheme → New Scheme
2. Name it with your name (e.g., "Snare-Jack")
3. Configure signing in Build Settings for that scheme

## Troubleshooting

**"Provisioning profile doesn't include entitlement" error:**
- Make sure your Apple Developer account has Apple Music Kit enabled
- Check that your Team ID is correct in LocalConfig.xcconfig
- Ensure your bundle identifier is unique and registered

**Still having conflicts:**
- Make sure `Configurations/LocalConfig.xcconfig` is in your `.gitignore`
- Never commit your personal LocalConfig.xcconfig file 