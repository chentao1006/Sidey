#!/bin/bash
set -e

SCHEME="Sidey-Appstore"
# Keep archives in Organizer across releases, even when package.sh cleans dist.
ARCHIVE_DIR="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)"
ARCHIVE_PATH="$ARCHIVE_DIR/$SCHEME $(date +%H.%M.%S).xcarchive"
mkdir -p "$ARCHIVE_DIR"

echo "📦 Archiving $SCHEME..."
xcodebuild archive \
    -project Sidey.xcodeproj \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    -xcconfig Sidey/Config.xcconfig \
    -allowProvisioningUpdates \
    AD_HOC_CODE_SIGNING_ALLOWED=NO

echo "Opening $ARCHIVE_PATH in Xcode Organizer..."
open -a Xcode "$ARCHIVE_PATH"
