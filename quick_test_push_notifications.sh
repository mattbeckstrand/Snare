#!/bin/bash

# Quick Push Notification Test Script
# This script helps you quickly test your push notification setup

echo "🧪 Push Notification Quick Test"
echo "================================"

# Check if we're in the right directory
if [ ! -f "supabase/config.toml" ]; then
    echo "❌ Error: Please run this script from the Snare project root directory"
    exit 1
fi

echo "✅ Found Supabase project"

# Check if edge function exists
if [ -d "supabase/functions/send-push-notification" ]; then
    echo "✅ Edge function exists locally"
else
    echo "❌ Edge function not found locally"
    echo "   Expected: supabase/functions/send-push-notification"
    exit 1
fi

# Check if database setup script exists
if [ -f "database_setup_push_notifications_safe.sql" ]; then
    echo "✅ Database setup script found"
else
    echo "❌ Database setup script not found"
    echo "   Expected: database_setup_push_notifications_safe.sql"
    exit 1
fi

# Check if debug script exists
if [ -f "debug_push_notifications.sql" ]; then
    echo "✅ Debug script found"
else
    echo "❌ Debug script not found"
    echo "   Expected: debug_push_notifications.sql"
    exit 1
fi

echo ""
echo "📋 Next Steps:"
echo "=============="
echo ""
echo "1. 🗄️  Database Setup:"
echo "   - Open your Supabase dashboard"
echo "   - Go to SQL Editor"
echo "   - Copy and paste the contents of database_setup_push_notifications_safe.sql"
echo "   - Run the script"
echo ""
echo "2. 🔍 Debug Database:"
echo "   - Copy and paste the contents of debug_push_notifications.sql"
echo "   - Run the script"
echo "   - Check for any error messages"
echo ""
echo "3. 🚀 Deploy Edge Function:"
echo "   cd supabase"
echo "   supabase start"
echo "   supabase functions deploy send-push-notification"
echo ""
echo "4. 📱 Test in App:"
echo "   - Build and run your app"
echo "   - Grant notification permissions"
echo "   - Check console for device token logs"
echo "   - Use PushNotificationTestView to test notifications"
echo ""
echo "5. 🔧 If Issues Persist:"
echo "   - Check PUSH_NOTIFICATION_TROUBLESHOOTING.md for detailed help"
echo "   - Look for error messages in console and database"
echo "   - Test on a real device (not simulator)"
echo ""

# Check if Supabase CLI is installed
if command -v supabase &> /dev/null; then
    echo "✅ Supabase CLI is installed"
    
    # Check if we can connect to Supabase
    echo "🔍 Checking Supabase connection..."
    if cd supabase && supabase status &> /dev/null; then
        echo "✅ Supabase is running"
    else
        echo "⚠️  Supabase might not be running"
        echo "   Run: cd supabase && supabase start"
    fi
    cd ..
else
    echo "⚠️  Supabase CLI not found"
    echo "   Install with: brew install supabase/tap/supabase"
fi

echo ""
echo "🎯 Quick Commands:"
echo "=================="
echo ""
echo "# Start Supabase:"
echo "cd supabase && supabase start"
echo ""
echo "# Deploy function:"
echo "supabase functions deploy send-push-notification"
echo ""
echo "# Check logs:"
echo "supabase functions logs send-push-notification"
echo ""
echo "# Test function:"
echo "curl -X POST 'http://localhost:54321/functions/v1/send-push-notification' \\"
echo "  -H 'Authorization: Bearer YOUR_ANON_KEY' \\"
echo "  -H 'Content-Type: application/json' \\"
echo "  -d '{\"userId\": \"YOUR_USER_ID\", \"title\": \"Test\", \"body\": \"Test\", \"type\": \"test\", \"data\": {}, \"badge\": 1}'"
echo ""

echo "✅ Quick test completed!"
echo "📖 See PUSH_NOTIFICATION_TROUBLESHOOTING.md for detailed help" 