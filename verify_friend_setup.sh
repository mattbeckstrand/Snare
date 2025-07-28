#!/bin/bash

echo "🔍 Friend Setup Verification"
echo "============================"
echo ""

# Check if LocalConfig.xcconfig exists
if [ -f "Configurations/LocalConfig.xcconfig" ]; then
    echo "✅ LocalConfig.xcconfig found"
    
    # Check Team ID
    TEAM_ID=$(grep -o 'DEVELOPMENT_TEAM = [^[:space:]]*' Configurations/LocalConfig.xcconfig | cut -d'=' -f2 | xargs)
    if [ "$TEAM_ID" = "ACT2996D3M" ]; then
        echo "✅ Team ID correct: $TEAM_ID"
    else
        echo "❌ Team ID incorrect: $TEAM_ID (should be ACT2996D3M)"
    fi
    
    # Check Bundle ID
    BUNDLE_ID=$(grep -o 'PRODUCT_BUNDLE_IDENTIFIER = [^[:space:]]*' Configurations/LocalConfig.xcconfig | cut -d'=' -f2 | xargs)
    if [ "$BUNDLE_ID" = "com.jackqcook.snare" ]; then
        echo "✅ Bundle ID correct: $BUNDLE_ID"
    else
        echo "❌ Bundle ID incorrect: $BUNDLE_ID (should be com.jackqcook.snare)"
    fi
else
    echo "❌ LocalConfig.xcconfig not found"
    echo "   Create it with:"
    echo "   DEVELOPMENT_TEAM = ACT2996D3M"
    echo "   PRODUCT_BUNDLE_IDENTIFIER = com.jackqcook.snare"
fi

echo ""
echo "📱 Xcode Configuration Check:"
echo "1. Open Xcode"
echo "2. Select Snare project"
echo "3. Select Snare target"
echo "4. Go to Build Settings"
echo "5. Search 'bundle identifier' - should show: com.jackqcook.snare"
echo "6. Search 'development team' - should show: ACT2996D3M"

echo ""
echo "🔧 Certificate Check:"
echo "1. Xcode → Preferences → Accounts"
echo "2. Select your Apple ID"
echo "3. Click 'Manage Certificates...'"
echo "4. Should see jackqcook's certificate imported"

echo ""
echo "📋 Next Steps:"
echo "1. Connect a physical device (not simulator)"
echo "2. Build and run the app"
echo "3. Grant notification permissions"
echo "4. Check Xcode console for device token messages"
echo "5. Run: ./check_database_tokens.sql"
echo "6. Run: ./test_push_function.sh"

echo ""
echo "✅ Success Indicators:"
echo "- App builds without signing errors"
echo "- Device token generated and stored"
echo "- Database shows tokens > 0"
echo "- Push notifications received" 