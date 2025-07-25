#!/bin/bash

echo "🔍 Checking Supabase environment variables for push notifications..."
echo ""

# Check if supabase CLI is installed
if ! command -v supabase &> /dev/null; then
    echo "❌ Supabase CLI not found. Please install it first:"
    echo "   npm install -g supabase"
    exit 1
fi

echo "📋 Current environment variables:"
echo ""

# Check each required environment variable
echo "APNS_KEY_ID:"
supabase secrets list | grep APNS_KEY_ID || echo "   ❌ Not set"

echo ""
echo "APNS_TEAM_ID:"
supabase secrets list | grep APNS_TEAM_ID || echo "   ❌ Not set"

echo ""
echo "APNS_BUNDLE_ID:"
supabase secrets list | grep APNS_BUNDLE_ID || echo "   ❌ Not set"

echo ""
echo "APNS_BUNDLE_ID_DEBUG:"
supabase secrets list | grep APNS_BUNDLE_ID_DEBUG || echo "   ❌ Not set"

echo ""
echo "APNS_ENVIRONMENT:"
supabase secrets list | grep APNS_ENVIRONMENT || echo "   ❌ Not set"

echo ""
echo "APNS_PRIVATE_KEY:"
if supabase secrets list | grep -q APNS_PRIVATE_KEY; then
    echo "   ✅ Set (length: $(supabase secrets list | grep APNS_PRIVATE_KEY | wc -c) characters)"
else
    echo "   ❌ Not set"
fi

echo ""
echo "🔧 To set these variables, use:"
echo "   supabase secrets set APNS_KEY_ID=your_key_id"
echo "   supabase secrets set APNS_TEAM_ID=your_team_id"
echo "   supabase secrets set APNS_BUNDLE_ID=com.snaremusic.snare"
echo "   supabase secrets set APNS_BUNDLE_ID_DEBUG=com.jackqcook.snare"
echo "   supabase secrets set APNS_ENVIRONMENT=production"
echo "   supabase secrets set APNS_PRIVATE_KEY='-----BEGIN PRIVATE KEY-----...'"
echo ""
echo "📝 Note: The APNS_PRIVATE_KEY should be the full PEM content including headers" 