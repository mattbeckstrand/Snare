#!/bin/bash

# Safe Entitlements Configuration Script
# This script safely adds entitlements to your Xcode project without breaking builds

echo "🔧 Safe Entitlements Configuration"
echo "=================================="

# Check if we're in the right directory
if [ ! -f "Snare.xcodeproj/project.pbxproj" ]; then
    echo "❌ Error: Please run this script from the Snare project root directory"
    exit 1
fi

echo "✅ Found Xcode project"

# Create backup of project.pbxproj
echo "📋 Creating backup of project.pbxproj..."
cp Snare.xcodeproj/project.pbxproj Snare.xcodeproj/project.pbxproj.backup
echo "✅ Backup created: Snare.xcodeproj/project.pbxproj.backup"

# Check if entitlements are already configured
if grep -q "CODE_SIGN_ENTITLEMENTS" Snare.xcodeproj/project.pbxproj; then
    echo "⚠️  Entitlements already configured in project.pbxproj"
    echo "   Current setting:"
    grep "CODE_SIGN_ENTITLEMENTS" Snare.xcodeproj/project.pbxproj
    echo ""
    echo "Do you want to update it? (y/n)"
    read -r response
    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        echo "❌ Aborted. No changes made."
        exit 0
    fi
fi

echo "🔍 Finding the main Snare target buildSettings..."

# Find the main Snare target buildSettings (the one with INFOPLIST_FILE)
MAIN_BUILD_SETTINGS_LINE=$(grep -n "INFOPLIST_FILE = Snare/Info.plist" Snare.xcodeproj/project.pbxproj | head -1 | cut -d: -f1)

if [ -z "$MAIN_BUILD_SETTINGS_LINE" ]; then
    echo "❌ Could not find main Snare target buildSettings"
    exit 1
fi

echo "✅ Found main buildSettings at line $MAIN_BUILD_SETTINGS_LINE"

# Find the start of this buildSettings block
BUILD_SETTINGS_START=$(grep -n "buildSettings = {" Snare.xcodeproj/project.pbxproj | head -1 | cut -d: -f1)

if [ -z "$BUILD_SETTINGS_START" ]; then
    echo "❌ Could not find buildSettings start"
    exit 1
fi

echo "✅ Found buildSettings start at line $BUILD_SETTINGS_START"

# Find the end of this buildSettings block (the closing brace)
BUILD_SETTINGS_END=$(grep -n "};" Snare.xcodeproj/project.pbxproj | awk -v start="$BUILD_SETTINGS_START" '$1 > start {print $1; exit}')

if [ -z "$BUILD_SETTINGS_END" ]; then
    echo "❌ Could not find buildSettings end"
    exit 1
fi

echo "✅ Found buildSettings end at line $BUILD_SETTINGS_END"

# Create a temporary file
TEMP_FILE=$(mktemp)

# Copy everything up to the buildSettings start
head -n $BUILD_SETTINGS_START Snare.xcodeproj/project.pbxproj > "$TEMP_FILE"

# Add the buildSettings opening
echo "				buildSettings = {" >> "$TEMP_FILE"

# Copy the existing buildSettings content
sed -n "$((BUILD_SETTINGS_START + 1)),$((BUILD_SETTINGS_END - 1))p" Snare.xcodeproj/project.pbxproj >> "$TEMP_FILE"

# Add the entitlements configuration
echo "				CODE_SIGN_ENTITLEMENTS = Snare/Snare.entitlements;" >> "$TEMP_FILE"

# Add the closing brace
echo "				};" >> "$TEMP_FILE"

# Copy everything after the buildSettings end
tail -n +$((BUILD_SETTINGS_END + 1)) Snare.xcodeproj/project.pbxproj >> "$TEMP_FILE"

# Replace the original file
mv "$TEMP_FILE" Snare.xcodeproj/project.pbxproj

echo "✅ Entitlements configuration added to project.pbxproj"

# Verify the change
echo "🔍 Verifying configuration..."
if grep -q "CODE_SIGN_ENTITLEMENTS" Snare.xcodeproj/project.pbxproj; then
    echo "✅ CODE_SIGN_ENTITLEMENTS found in project.pbxproj:"
    grep "CODE_SIGN_ENTITLEMENTS" Snare.xcodeproj/project.pbxproj
else
    echo "❌ CODE_SIGN_ENTITLEMENTS not found - something went wrong"
    echo "   Restoring backup..."
    cp Snare.xcodeproj/project.pbxproj.backup Snare.xcodeproj/project.pbxproj
    exit 1
fi

echo ""
echo "🎯 Next Steps:"
echo "=============="
echo ""
echo "1. Open Xcode"
echo "2. Clean Build Folder: Product → Clean Build Folder"
echo "3. Build Project: Product → Build"
echo "4. Run on Device (not simulator)"
echo "5. Check console for device token logs"
echo ""
echo "If anything goes wrong, restore the backup:"
echo "cp Snare.xcodeproj/project.pbxproj.backup Snare.xcodeproj/project.pbxproj"
echo ""

echo "✅ Safe entitlements configuration completed!" 