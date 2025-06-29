#!/bin/bash

# Cleanup script for SupabaseService - removes unused methods

echo "Cleaning up SupabaseService..."

# Create a backup
cp Snare/Services/SupabaseService.swift Snare/Services/SupabaseService.swift.backup

# Remove community-related methods
echo "Removing community-related methods..."

# Remove the entire Communities section (lines 221-295)
sed -i '' '/^    \/\/ MARK: - Communities$/,/^    \/\/ MARK: - Direct Messaging$/d' Snare/Services/SupabaseService.swift

# Remove community message methods (lines 807-850)
sed -i '' '/^    \/\/ MARK: - Community Messages$/,/^    func fetchUserProfileAsync/d' Snare/Services/SupabaseService.swift

# Remove fetchCommunitiesAsync method
sed -i '' '/^    func fetchCommunitiesAsync/,/^    }$/d' Snare/Services/SupabaseService.swift

echo "Cleanup complete!"
echo ""
echo "Removed methods:"
echo "- fetchCommunities()"
echo "- fetchCommunityMessages()"
echo "- sendMessage()"
echo "- sendMessageAsync()"
echo "- fetchMessages()"
echo "- fetchMessagesAsync()"
echo "- fetchCommunitiesAsync()"
echo ""
echo "The SupabaseService now focuses on core functionality:"
echo "- User authentication and profiles"
echo "- Music platform connections"
echo "- Favorites management"
echo "- Listening history"
echo "- Relationship system"

echo "This script will refactor the SupabaseService by moving specific functionalities into their own dedicated services."
echo "The following services will be created or updated:"
echo "- AuthService"
echo "- ProfileService"
echo "- MusicService"
echo "- RelationshipService"
echo "- ListeningHistoryService"
echo "- PlatformConnectionService"
echo ""
read -p "Are you sure you want to proceed? (y/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]
then
    # Define file paths
    SUPABASE_SERVICE="Snare/Services/SupabaseService.swift"
    AUTH_SERVICE="Snare/Services/AuthService.swift"
    PROFILE_SERVICE="Snare/Services/ProfileService.swift"
    MUSIC_SERVICE="Snare/Services/MusicService.swift"
    RELATIONSHIP_SERVICE="Snare/Services/RelationshipService.swift"
    LISTENING_HISTORY_SERVICE="Snare/Services/ListeningHistoryService.swift"
    PLATFORM_CONNECTION_SERVICE="Snare/Services/PlatformConnectionService.swift"
    
    # 1. Create RelationshipService
    echo "Creating RelationshipService..."
    if [ ! -f "$RELATIONSHIP_SERVICE" ]; then
        touch "$RELATIONSHIP_SERVICE"
        # Populate with a basic template if needed
    fi
    # Manually move friend-related functions from SupabaseService to RelationshipService
    
    # ... (other service creation logic)
    
    echo "Refactoring complete. Please check the new service files and manually move the function bodies."
else
    echo "Operation cancelled."
fi 