#!/bin/bash

echo "🔍 Verifying Team and Bundle Configuration"
echo "=========================================="

# Check current configuration
echo ""
echo "📱 Current Xcode Configuration:"
echo "  Bundle ID: $(grep -o 'PRODUCT_BUNDLE_IDENTIFIER = [^[:space:]]*' Configurations/Debug.xcconfig | cut -d'=' -f2 | xargs)"
echo "  Team ID: $(grep -o 'DEVELOPMENT_TEAM = [^[:space:]]*' Configurations/Debug.xcconfig | cut -d'=' -f2 | xargs)"

# Check if LocalConfig overrides
if [ -f "Configurations/LocalConfig.xcconfig" ]; then
    echo ""
    echo "🔧 Local Overrides (LocalConfig.xcconfig):"
    echo "  Bundle ID: $(grep -o 'PRODUCT_BUNDLE_IDENTIFIER = [^[:space:]]*' Configurations/LocalConfig.xcconfig 2>/dev/null | cut -d'=' -f2 | xargs || echo 'Not set')"
    echo "  Team ID: $(grep -o 'DEVELOPMENT_TEAM = [^[:space:]]*' Configurations/LocalConfig.xcconfig 2>/dev/null | cut -d'=' -f2 | xargs || echo 'Not set')"
else
    echo ""
    echo "⚠️  No LocalConfig.xcconfig found"
fi

echo ""
echo "✅ Required Configuration for Push Notifications:"
echo "  Bundle ID: com.jackqcook.snare"
echo "  Team ID: ACT2996D3M"
echo "  APNs Key ID: XPG65TL839"

echo ""
echo "📋 Instructions for your friend:"
echo "1. Create Configurations/LocalConfig.xcconfig"
echo "2. Set DEVELOPMENT_TEAM = ACT2996D3M"
echo "3. Set PRODUCT_BUNDLE_IDENTIFIER = com.jackqcook.snare"
echo "4. Make sure he's added to your Apple Developer team"
echo "5. Test on a physical device (not simulator)"

echo ""
echo "🔗 Apple Developer Team Setup:"
echo "1. Go to developer.apple.com"
echo "2. Navigate to Certificates, Identifiers & Profiles"
echo "3. Go to People > All"
echo "4. Add your friend as a Developer role"
echo "5. They'll receive an email to accept the invitation" 