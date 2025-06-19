#!/bin/bash

# Cleanup script for Snare project - removes unused files

echo "Cleaning up unused files from Snare project..."

# Remove unused community-related files
echo "Removing unused community files..."
rm -f Snare/Views/CommunitiesView.swift
rm -f Snare/Views/CommunityView.swift
rm -f Snare/Views/CommunityDetailView.swift
rm -f Snare/Views/CommunityCard.swift

# Remove unused model files
echo "Removing unused model files..."
rm -f Snare/Models/Community.swift
rm -f Snare/Models/CommunityMessage.swift
rm -f Snare/Models/Conversation.swift
rm -f Snare/Models/DirectMessage.swift
rm -f Snare/Models/StatsModels.swift

# Remove unused view files
echo "Removing unused view files..."
rm -f Snare/Views/AppleMusicTestView.swift

echo "Cleanup complete!"
echo ""
echo "Removed files:"
echo "- CommunitiesView.swift (not used in navigation)"
echo "- CommunityView.swift (not used in navigation)"
echo "- CommunityDetailView.swift (not used in navigation)"
echo "- CommunityCard.swift (not used in navigation)"
echo "- Community.swift (unused model)"
echo "- CommunityMessage.swift (unused model)"
echo "- Conversation.swift (unused model)"
echo "- DirectMessage.swift (unused model)"
echo "- StatsModels.swift (unused model)"
echo "- AppleMusicTestView.swift (test view)"
echo ""
echo "The project now focuses on core functionality:"
echo "- User profiles and favorites"
echo "- Music platform integration"
echo "- Listening history"
echo "- Friends system" 