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
echo "- Friends system" 