#!/bin/bash

# Final Push Notification Configuration Check
# This script verifies that everything is properly set up for push notifications

echo "🎯 Final Push Notification Configuration Check"
echo "=============================================="

# Check if we're in the right directory
if [ ! -f "Snare.xcodeproj/project.pbxproj" ]; then
    echo "❌ Error: Please run this script from the Snare project root directory"
    exit 1
fi

echo "✅ Found Xcode project"

# Check 1: Entitlements file exists and has correct content
echo ""
echo "🔍 Check 1: Entitlements File"
echo "============================="

if [ -f "Snare/Snare.entitlements" ]; then
    echo "✅ Entitlements file exists: Snare/Snare.entitlements"
    
    if grep -q "aps-environment" "Snare/Snare.entitlements"; then
        echo "✅ aps-environment found in entitlements file"
        echo "   Content:"
        cat Snare/Snare.entitlements
    else
        echo "❌ aps-environment NOT found in entitlements file"
    fi
else
    echo "❌ Entitlements file not found: Snare/Snare.entitlements"
fi

# Check 2: Project.pbxproj has entitlements reference
echo ""
echo "🔍 Check 2: Project Configuration"
echo "================================="

if grep -q "CODE_SIGN_ENTITLEMENTS" Snare.xcodeproj/project.pbxproj; then
    echo "✅ CODE_SIGN_ENTITLEMENTS found in project.pbxproj"
    echo "   Setting:"
    grep "CODE_SIGN_ENTITLEMENTS" Snare.xcodeproj/project.pbxproj
else
    echo "❌ CODE_SIGN_ENTITLEMENTS NOT found in project.pbxproj"
fi

# Check 3: Database setup scripts exist
echo ""
echo "🔍 Check 3: Database Setup"
echo "=========================="

if [ -f "database_setup_push_notifications_safe.sql" ]; then
    echo "✅ Database setup script exists"
else
    echo "❌ Database setup script not found"
fi

if [ -f "debug_push_notifications.sql" ]; then
    echo "✅ Debug script exists"
else
    echo "❌ Debug script not found"
fi

# Check 4: Edge function exists
echo ""
echo "🔍 Check 4: Edge Function"
echo "========================="

if [ -d "supabase/functions/send-push-notification" ]; then
    echo "✅ Edge function exists locally"
    
    if [ -f "supabase/functions/send-push-notification/index.ts" ]; then
        echo "✅ Edge function index.ts exists"
    else
        echo "❌ Edge function index.ts not found"
    fi
else
    echo "❌ Edge function not found locally"
fi

# Check 5: App files exist
echo ""
echo "🔍 Check 5: App Files"
echo "===================="

if [ -f "Snare/Services/PushNotificationService.swift" ]; then
    echo "✅ PushNotificationService.swift exists"
else
    echo "❌ PushNotificationService.swift not found"
fi

if [ -f "Snare/AppDelegate.swift" ]; then
    echo "✅ AppDelegate.swift exists"
else
    echo "❌ AppDelegate.swift not found"
fi

if [ -f "Snare/Views/PushNotificationTestView.swift" ]; then
    echo "✅ PushNotificationTestView.swift exists"
else
    echo "❌ PushNotificationTestView.swift not found"
fi

# Summary
echo ""
echo "🎯 Configuration Summary"
echo "======================="

ENTITLEMENTS_OK=false
PROJECT_OK=false
DB_SCRIPTS_OK=false
EDGE_FUNCTION_OK=false
APP_FILES_OK=false

if [ -f "Snare/Snare.entitlements" ] && grep -q "aps-environment" "Snare/Snare.entitlements"; then
    ENTITLEMENTS_OK=true
fi

if grep -q "CODE_SIGN_ENTITLEMENTS" Snare.xcodeproj/project.pbxproj; then
    PROJECT_OK=true
fi

if [ -f "database_setup_push_notifications_safe.sql" ] && [ -f "debug_push_notifications.sql" ]; then
    DB_SCRIPTS_OK=true
fi

if [ -d "supabase/functions/send-push-notification" ] && [ -f "supabase/functions/send-push-notification/index.ts" ]; then
    EDGE_FUNCTION_OK=true
fi

if [ -f "Snare/Services/PushNotificationService.swift" ] && [ -f "Snare/AppDelegate.swift" ]; then
    APP_FILES_OK=true
fi

echo "Entitlements File:     $([ "$ENTITLEMENTS_OK" = true ] && echo "✅" || echo "❌")"
echo "Project Configuration: $([ "$PROJECT_OK" = true ] && echo "✅" || echo "❌")"
echo "Database Scripts:      $([ "$DB_SCRIPTS_OK" = true ] && echo "✅" || echo "❌")"
echo "Edge Function:         $([ "$EDGE_FUNCTION_OK" = true ] && echo "✅" || echo "❌")"
echo "App Files:             $([ "$APP_FILES_OK" = true ] && echo "✅" || echo "❌")"

echo ""
echo "🎯 Next Steps"
echo "============="

if [ "$ENTITLEMENTS_OK" = true ] && [ "$PROJECT_OK" = true ]; then
    echo "✅ Entitlements are properly configured!"
    echo ""
    echo "1. Open Xcode"
    echo "2. Clean Build Folder: Product → Clean Build Folder"
    echo "3. Build Project: Product → Build"
    echo "4. Run on Device (not simulator)"
    echo "5. Check console for:"
    echo "   ✅ [AppDelegate] Device Token received: [64-character hex string]"
    echo ""
    echo "6. If device token is received, proceed with:"
    echo "   - Run database_setup_push_notifications_safe.sql in Supabase"
    echo "   - Deploy edge function: supabase functions deploy send-push-notification"
    echo "   - Test push notifications in the app"
else
    echo "❌ Entitlements are not properly configured"
    echo "   Please run the safe_add_entitlements.sh script first"
fi

echo ""
echo "✅ Final check completed!" 