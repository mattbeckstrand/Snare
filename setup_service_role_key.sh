#!/bin/bash

# Setup Service Role Key Script
# This script helps you set the service role key in Supabase secrets

echo "🔑 Setting up Service Role Key"
echo "=============================="
echo ""

# Check if service role key is provided
if [ $# -ne 1 ]; then
    echo "Usage: $0 <SERVICE_ROLE_KEY>"
    echo ""
    echo "To get your service role key:"
    echo "1. Go to your Supabase dashboard: https://supabase.com/dashboard"
    echo "2. Select your project"
    echo "3. Go to Settings → API"
    echo "4. Copy the 'service_role' key (starts with 'eyJ...')"
    echo ""
    echo "Example: $0 eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9..."
    exit 1
fi

SERVICE_ROLE_KEY=$1

echo "Setting Supabase service role key..."
echo ""

# Set the service role key secret
echo "Setting SUPABASE_SERVICE_ROLE_KEY..."
supabase secrets set SUPABASE_SERVICE_ROLE_KEY="$SERVICE_ROLE_KEY"

echo ""
echo "✅ Service role key set successfully!"
echo ""
echo "To verify, run:"
echo "  supabase secrets list | grep SUPABASE_SERVICE_ROLE_KEY"
echo ""
echo "Now redeploy the edge function:"
echo "  supabase functions deploy send-push-notification" 