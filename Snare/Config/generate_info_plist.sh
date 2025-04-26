#!/bin/bash

# This script generates the Info.plist file from environment variables
# Usage: ./generate_info_plist.sh

# Check if .env file exists
if [ ! -f .env ]; then
    echo "Error: .env file not found. Please create a .env file with your API keys."
    exit 1
fi

# Source the .env file
source .env

# Check if all required environment variables are set
required_vars=(
    "SUPABASE_URL"
    "SUPABASE_ANON_KEY"
    "SPOTIFY_CLIENT_ID"
    "SPOTIFY_CLIENT_SECRET"
    "APPLE_TEAM_ID"
    "APPLE_MUSIC_KEY_ID"
)

for var in "${required_vars[@]}"; do
    if [ -z "${!var}" ]; then
        echo "Error: $var is not set in .env file."
        exit 1
    fi
done

# Create Info.plist from template
cp Info.plist.template Info.plist

# Replace placeholders with actual values
sed -i '' "s|YOUR_SUPABASE_URL|$SUPABASE_URL|g" Info.plist
sed -i '' "s|YOUR_SUPABASE_ANON_KEY|$SUPABASE_ANON_KEY|g" Info.plist
sed -i '' "s|YOUR_SPOTIFY_CLIENT_ID|$SPOTIFY_CLIENT_ID|g" Info.plist
sed -i '' "s|YOUR_SPOTIFY_CLIENT_SECRET|$SPOTIFY_CLIENT_SECRET|g" Info.plist
sed -i '' "s|YOUR_APPLE_TEAM_ID|$APPLE_TEAM_ID|g" Info.plist
sed -i '' "s|YOUR_APPLE_MUSIC_KEY_ID|$APPLE_MUSIC_KEY_ID|g" Info.plist

echo "Info.plist generated successfully!" 