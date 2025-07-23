#!/bin/bash

# Verify Push Notification Entitlements Script
# This script helps verify that your app has the correct entitlements

echo "🔍 Verifying Push Notification Entitlements"
echo "============================================"

# Check if we're in the right directory
if [ ! -f "Snare.xcodeproj/project.pbxproj" ]; then
    echo "❌ Error: Please run this script from the Snare project root directory"
    exit 1
fi

echo "✅ Found Xcode project"

# Check if entitlements files exist
if [ -f "Snare/Snare.entitlements" ]; then
    echo "✅ Main entitlements file exists: Snare/Snare.entitlements"
    
    # Check if aps-environment is in the file
    if grep -q "aps-environment" "Snare/Snare.entitlements"; then
        echo "✅ aps-environment found in main entitlements file"
    else
        echo "❌ aps-environment NOT found in main entitlements file"
    fi
else
    echo "❌ Main entitlements file not found: Snare/Snare.entitlements"
fi

if [ -f "Snare/Snare-Push.entitlements" ]; then
    echo "✅ Alternative entitlements file exists: Snare/Snare-Push.entitlements"
    
    # Check if aps-environment is in the file
    if grep -q "aps-environment" "Snare/Snare-Push.entitlements"; then
        echo "✅ aps-environment found in alternative entitlements file"
    else
        echo "❌ aps-environment NOT found in alternative entitlements file"
    fi
else
    echo "❌ Alternative entitlements file not found: Snare/Snare-Push.entitlements"
fi

echo ""
echo "📋 Manual Verification Steps:"
echo "============================="
echo ""
echo "1. Open Snare.xcodeproj in Xcode"
echo "2. Select the 'Snare' project (blue icon)"
echo "3. Select the 'Snare' target (not the project)"
echo "4. Go to 'Signing & Capabilities' tab"
echo "5. Check these items:"
echo "   - [ ] 'Push Notifications' capability is added"
echo "   - [ ] 'Entitlements File' field shows 'Snare/Snare.entitlements'"
echo "   - [ ] 'Code Signing Entitlements' in Build Settings shows 'Snare/Snare.entitlements'"
echo ""
echo "6. If 'Push Notifications' is not in capabilities:"
echo "   - Click the '+' button"
echo "   - Search for 'Push Notifications'"
echo "   - Add it"
echo ""
echo "7. If entitlements file is not set:"
echo "   - In 'Signing & Capabilities', set 'Entitlements File' to 'Snare/Snare.entitlements'"
echo "   - In 'Build Settings', search for 'entitlements'"
echo "   - Set 'Code Signing Entitlements' to 'Snare/Snare.entitlements'"
echo ""

# Check if we can find the project.pbxproj file and look for entitlements references
if [ -f "Snare.xcodeproj/project.pbxproj" ]; then
    echo "🔍 Checking project.pbxproj for entitlements references..."
    
    if grep -q "CODE_SIGN_ENTITLEMENTS" "Snare.xcodeproj/project.pbxproj"; then
        echo "✅ CODE_SIGN_ENTITLEMENTS found in project.pbxproj"
        echo "   Current setting:"
        grep "CODE_SIGN_ENTITLEMENTS" "Snare.xcodeproj/project.pbxproj" | head -1
    else
        echo "❌ CODE_SIGN_ENTITLEMENTS NOT found in project.pbxproj"
        echo "   This means entitlements are not configured in the project"
    fi
fi

echo ""
echo "🎯 Next Steps After Fixing Entitlements:"
echo "========================================"
echo ""
echo "1. Clean Build Folder: Product → Clean Build Folder"
echo "2. Build Project: Product → Build"
echo "3. Run on Device (not simulator)"
echo "4. Check console for:"
echo "   ✅ [AppDelegate] Device Token received: [64-character hex string]"
echo "5. Test push notifications in the app"
echo ""

echo "✅ Entitlements verification completed!"
echo "📖 See FIX_PUSH_NOTIFICATION_ENTITLEMENTS.md for detailed help" 