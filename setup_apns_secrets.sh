#!/bin/bash

# APNs Setup Script for Snare
# This script helps you set up APNs environment variables in Supabase

echo "🍎 APNs Setup for Snare"
echo "========================"
echo ""

# Check if required information is provided
if [ $# -ne 4 ]; then
    echo "Usage: $0 <KEY_ID> <TEAM_ID> <PRIVATE_KEY_FILE> <BUNDLE_ID>"
    echo ""
    echo "Example: $0 ABC123DEF4 TT12345678 /path/to/AuthKey_ABC123DEF4.p8 com.jackqcook.snare"
    echo ""
    echo "To get these values:"
    echo "1. KEY_ID: From Apple Developer Console → Keys → Your APNs Key"
    echo "2. TEAM_ID: From Apple Developer Console → Membership"
    echo "3. PRIVATE_KEY_FILE: Path to your downloaded .p8 file"
    echo "4. BUNDLE_ID: Your app's bundle identifier (com.jackqcook.snare)"
    exit 1
fi

KEY_ID=$1
TEAM_ID=$2
PRIVATE_KEY_FILE=$3
BUNDLE_ID=$4

echo "Setting up APNs with:"
echo "  Key ID: $KEY_ID"
echo "  Team ID: $TEAM_ID"
echo "  Private Key File: $PRIVATE_KEY_FILE"
echo "  Bundle ID: $BUNDLE_ID"
echo ""

# Check if private key file exists
if [ ! -f "$PRIVATE_KEY_FILE" ]; then
    echo "❌ Error: Private key file not found: $PRIVATE_KEY_FILE"
    exit 1
fi

# Read private key content
PRIVATE_KEY_CONTENT=$(cat "$PRIVATE_KEY_FILE")

echo "Setting Supabase secrets..."
echo ""

# Set the secrets
echo "Setting APNS_KEY_ID..."
supabase secrets set APNS_KEY_ID="$KEY_ID"

echo "Setting APNS_TEAM_ID..."
supabase secrets set APNS_TEAM_ID="$TEAM_ID"

echo "Setting APNS_PRIVATE_KEY..."
supabase secrets set APNS_PRIVATE_KEY="$PRIVATE_KEY_CONTENT"

echo "Setting APNS_BUNDLE_ID..."
supabase secrets set APNS_BUNDLE_ID="$BUNDLE_ID"

echo ""
echo "✅ APNs secrets set successfully!"
echo ""
echo "To verify, run:"
echo "  supabase secrets list | grep APNS"
echo ""
echo "To test push notifications, run the test script:"
echo "  sqlite3 test_push_notifications_script.sql" 