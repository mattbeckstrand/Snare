#!/bin/bash

# Path to your project.pbxproj file
PBXPROJ_PATH="Snare.xcodeproj/project.pbxproj"

# Backup the original file
cp "$PBXPROJ_PATH" "${PBXPROJ_PATH}.backup"

# Update the project file to use the custom Info.plist and disable auto-generation
sed -i '' 's/GENERATE_INFOPLIST_FILE = YES;/GENERATE_INFOPLIST_FILE = NO;/g' "$PBXPROJ_PATH"
sed -i '' 's/INFOPLIST_FILE = "Snare\/Info.plist";/INFOPLIST_FILE = "Snare\/Info.plist";/g' "$PBXPROJ_PATH"

echo "Project file has been updated. A backup was created at ${PBXPROJ_PATH}.backup"
echo "Please clean and rebuild your project." 