# Snare Project Setup Guide - Multi-Developer Configuration

Hey! This guide will help you set up the Snare project so we can both work on it without conflicts over Apple Developer signing settings.

## What This Solves
- No more "provisioning profile doesn't include entitlement" errors
- No more git conflicts when we both commit signing changes
- We can each use our own Apple Developer accounts
- We can both run the app on our devices simultaneously

## Prerequisites
- You have Xcode installed
- You have an Apple Developer account
- You have access to the Snare repository

## Step-by-Step Setup

### Step 1: Get the Latest Code
```bash
# Navigate to your project directory
cd path/to/your/Snare/project

# Pull the latest changes
git pull origin main
```

### Step 2: Find Your Apple Developer Team ID
1. **Open Xcode** (any project or just Xcode itself)
2. **Go to Xcode menu → Preferences** (or Xcode → Settings on newer versions)
3. **Click the "Accounts" tab**
4. **Select your Apple ID** from the list
5. **Find your Team ID** - it's shown next to your team name (looks like "ABC123DEF4")
6. **Write down this Team ID** - you'll need it in the next step

### Step 3: Create Your Personal Configuration File
```bash
# From the Snare project root directory, run:
cp Configurations/LocalConfig.xcconfig.template LocalConfig.xcconfig
```

### Step 4: Edit Your Personal Settings
1. **Open the file `LocalConfig.xcconfig`** (it's now in the project root)
2. **Replace the template values** with your information:

```
// LocalConfig.xcconfig
// Copy this file to LocalConfig.xcconfig and customize for your setup
// This file should be in .gitignore so it won't be committed

// Your personal development team ID (from Step 2)
DEVELOPMENT_TEAM = YOUR_ACTUAL_TEAM_ID_HERE

// Your personal bundle identifier (change "yourname" to your actual name)
PRODUCT_BUNDLE_IDENTIFIER = com.yourname.snare

// You can also override other settings here
// CODE_SIGN_IDENTITY = Apple Development
// PROVISIONING_PROFILE_SPECIFIER = 
```

**Example:** If your name is John Smith and your Team ID is ABC123DEF4:
```
DEVELOPMENT_TEAM = ABC123DEF4
PRODUCT_BUNDLE_IDENTIFIER = com.johnsmith.snare
```

3. **Save the file**

### Step 5: Configure Xcode Project
1. **Open `Snare.xcodeproj` in Xcode**
2. **Click on the blue "Snare" project icon** at the very top of the left navigator
3. **Make sure you see the project settings** (not a file editor)
4. **Click the "Info" tab** at the top of the main panel
5. **Look for the "Configurations" section**
6. **Click the small arrows** next to "Debug" and "Release" to expand them
7. **For the main "Snare" target** (not SnareTests or SnareUITests):
   - Click the dropdown next to "Debug" → Select **"Debug"**
   - Click the dropdown next to "Release" → Select **"Release"**

### Step 6: Verify Everything Works
1. **Go to the "Build Settings" tab** (next to Info)
2. **In the search box, type "development team"**
3. **You should see your Team ID** in the DEVELOPMENT_TEAM field
4. **Search for "product bundle identifier"**
5. **You should see your bundle identifier** (com.yourname.snare)
6. **Try building the project** (Cmd+B) - it should build without errors

### Step 7: Test on Device (Optional)
1. **Connect your iPhone/iPad**
2. **Select your device** in the toolbar
3. **Try running the app** (Cmd+R)
4. **It should install and run** without signing errors

## Important Rules

### ✅ DO:
- Always pull the latest changes before starting work
- Keep your `LocalConfig.xcconfig` file updated with your settings
- Use your own bundle identifier for testing

### ❌ DON'T:
- **NEVER commit the `LocalConfig.xcconfig` file** - it's personal to you
- Don't modify the shared `Debug.xcconfig` or `Release.xcconfig` files
- Don't change signing settings in Xcode's GUI anymore

## Troubleshooting

### "Could not find included file" Error
- Make sure you copied the template correctly: `cp Configurations/LocalConfig.xcconfig.template LocalConfig.xcconfig`
- Make sure the file is in the project root (same level as Snare.xcodeproj)

### "Provisioning profile doesn't include entitlement" Error
- Double-check your Team ID is correct
- Make sure your Apple Developer account has Apple Music Kit enabled
- Try cleaning the build folder (Product → Clean Build Folder)

### "No signing certificate" Error
- Open Xcode Preferences → Accounts
- Select your Apple ID and click "Download Manual Profiles"
- Make sure you have a valid development certificate

### Still Having Issues?
1. Check that your Apple Developer account is active
2. Make sure you have the Apple Music Kit entitlement enabled
3. Try creating a new iOS app in your Apple Developer portal to verify your account works
4. Send me a screenshot of the error and I'll help debug

## How This Works
- We each have our own `LocalConfig.xcconfig` file with our personal settings
- The shared `Debug.xcconfig` and `Release.xcconfig` files reference our personal settings
- Git ignores the personal files, so no more conflicts
- We can both run the app with our own signing while working on the same codebase

That's it! Once you complete these steps, we should be able to work together without any signing conflicts. Let me know if you hit any issues! 