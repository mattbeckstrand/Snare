#!/bin/bash

# Quick Push Notification Testing Script
# This script helps you quickly test push notifications

echo "🧪 Quick Push Notification Testing"
echo "=================================="
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    local status=$1
    local message=$2
    case $status in
        "success")
            echo -e "${GREEN}✅ $message${NC}"
            ;;
        "error")
            echo -e "${RED}❌ $message${NC}"
            ;;
        "warning")
            echo -e "${YELLOW}⚠️  $message${NC}"
            ;;
        "info")
            echo -e "${BLUE}ℹ️  $message${NC}"
            ;;
    esac
}

# Check if we're in the right directory
if [ ! -f "Snare.xcodeproj/project.pbxproj" ]; then
    print_status "error" "Please run this script from your Snare project root directory"
    exit 1
fi

print_status "info" "Starting push notification testing..."

# Step 1: Check if Supabase CLI is installed
if ! command -v supabase &> /dev/null; then
    print_status "warning" "Supabase CLI not found. Please install it first:"
    echo "   npm install -g supabase"
    echo "   or visit: https://supabase.com/docs/guides/cli"
    echo ""
fi

# Step 2: Check if edge function exists
if [ ! -d "supabase/functions/send-push-notification" ]; then
    print_status "error" "Push notification edge function not found"
    print_status "info" "Please ensure the function is in: supabase/functions/send-push-notification"
    exit 1
fi

print_status "success" "Edge function found"

# Step 3: Deploy edge function
print_status "info" "Deploying edge function..."
cd supabase/functions/send-push-notification

if supabase functions deploy send-push-notification; then
    print_status "success" "Edge function deployed successfully"
else
    print_status "error" "Failed to deploy edge function"
    exit 1
fi

cd ../../..

# Step 4: Check entitlements
if grep -q "aps-environment" "Snare/Snare.entitlements"; then
    print_status "success" "Push notification entitlements found"
else
    print_status "error" "Push notification entitlements missing"
    print_status "info" "Please add aps-environment to Snare/Snare.entitlements"
fi

# Step 5: Build the app
print_status "info" "Building the app..."
if xcodebuild -scheme Snare -destination 'platform=iOS Simulator,name=iPhone 15' build; then
    print_status "success" "App built successfully"
else
    print_status "error" "App build failed"
    exit 1
fi

# Step 6: Provide next steps
echo ""
print_status "info" "Next steps:"
echo ""
echo "1. 📱 Run the app on a device or simulator"
echo "2. 🔔 Grant notification permissions when prompted"
echo "3. 🧪 Navigate to Settings → Notifications in the app"
echo "4. 🔘 Tap 'Send Test Notification' to test local notifications"
echo "5. 📊 Check console logs for device token registration"
echo "6. 🗄️  Run the SQL test script in Supabase dashboard"
echo ""
echo "📋 SQL Test Script: test_push_notifications_comprehensive.sql"
echo "📱 Swift Test View: test_push_notifications_swift.swift"
echo "📖 Full Guide: PUSH_NOTIFICATION_TESTING_GUIDE.md"
echo ""

# Step 7: Check if user wants to run SQL tests
read -p "Would you like to open the SQL test script? (y/n): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    if command -v open &> /dev/null; then
        open test_push_notifications_comprehensive.sql
    elif command -v xdg-open &> /dev/null; then
        xdg-open test_push_notifications_comprehensive.sql
    else
        print_status "info" "Please open test_push_notifications_comprehensive.sql manually"
    fi
fi

print_status "success" "Quick test setup completed!"
echo ""
print_status "info" "For detailed testing, follow the guide in PUSH_NOTIFICATION_TESTING_GUIDE.md" 