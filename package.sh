#!/bin/bash

# Configuration
PROJECT_NAME="Sidey"
SCHEME="Sidey"
BUNDLE_ID="com.ct106.sidey"
TEAM_ID="U2NEAJ73J2"
APP_NAME="${PROJECT_NAME}.app"
RESULT_DIR="./dist"
ARCHIVE_PATH="${RESULT_DIR}/${PROJECT_NAME}.xcarchive"
EXPORT_PATH="${RESULT_DIR}/exported"
DMG_NAME="${PROJECT_NAME}.dmg"
DMG_PATH="${RESULT_DIR}/${DMG_NAME}"
VERSION="$1"

# --- Check for Notarization Credentials ---
# You can set these environment variables globally or replace them here
APPLE_ID="${APPLE_ID}"
APPLE_PASSWORD="${APPLE_PASSWORD}"
DEVELOPER_ID_APPLICATION="${DEVELOPER_ID_APPLICATION:-Developer ID Application: Tao Chen (${TEAM_ID})}"
SPARKLE_BIN_PATH="./Sparkle/bin" # Downloaded during build if missing

# --- Ensure Sparkle tools exist locally ---
if [ ! -x "${SPARKLE_BIN_PATH}/generate_appcast" ]; then
    echo "⬇️ Sparkle tools not found at ${SPARKLE_BIN_PATH}. Downloading..."
    mkdir -p Sparkle_tmp
    
    # Simple logic to find latest Sparkle release asset (.tar.xz)
    SPARKLE_URL=$(curl -s https://api.github.com/repos/sparkle-project/Sparkle/releases/latest | grep "browser_download_url" | grep "tar.xz" | head -n 1 | cut -d '"' -f 4)
    
    if [ -z "$SPARKLE_URL" ]; then
        echo "❌ Error: Failed to find Sparkle download URL."
        exit 1
    fi
    
    curl -L "$SPARKLE_URL" -o sparkle_dist.tar.xz
    tar -xf sparkle_dist.tar.xz -C Sparkle_tmp
    
    # Move bin to our local Sparkle folder
    mkdir -p Sparkle
    cp -R Sparkle_tmp/bin Sparkle/
    
    # Cleanup
    rm -rf Sparkle_tmp sparkle_dist.tar.xz
    echo "✅ Sparkle tools installed to ./Sparkle/bin"
fi

set -e

echo "🚀 Starting packaging process for ${PROJECT_NAME}..."

# 1. Clean and Create result directory
rm -rf "${RESULT_DIR}"
mkdir -p "${RESULT_DIR}"

# 2. Archive
echo "📦 Archiving the app..."
xcodebuild archive \
    -project "${PROJECT_NAME}.xcodeproj" \
    -scheme "${SCHEME}" \
    -configuration Release \
    -archivePath "${ARCHIVE_PATH}" \
    -xcconfig "Sidey/Config.xcconfig" \
    AD_HOC_CODE_SIGNING_ALLOWED=NO \
    ENABLE_HARDENED_RUNTIME=YES

# Restore missing links in the versioned Sparkle bundle before Xcode re-signs it.
ARCHIVED_APP="${ARCHIVE_PATH}/Products/Applications/${APP_NAME}"
SPARKLE_FRAMEWORK="${ARCHIVED_APP}/Contents/Frameworks/Sparkle.framework"
(
    cd "$SPARKLE_FRAMEWORK"
    if [[ ! -e Versions/Current && ! -L Versions/Current ]]; then
        versions=(Versions/*/Sparkle)
        [[ ${#versions[@]} == 1 && -f "${versions[0]}" ]] || exit 1
        ln -s "$(basename "$(dirname "${versions[0]}")")" Versions/Current
    fi
    for entry in Sparkle Resources Autoupdate Updater.app XPCServices; do
        if [[ -e "Versions/Current/$entry" && ! -e "$entry" && ! -L "$entry" ]]; then
            ln -s "Versions/Current/$entry" "$entry"
        fi
    done
)
codesign --verify --deep --strict -R="anchor apple generic and identifier \"$BUNDLE_ID\"" "$ARCHIVED_APP"

# 3. Export Archive
# Ensure ExportOptions.plist exists
if [ ! -f "ExportOptions.plist" ]; then
    echo "📝 ExportOptions.plist not found, creating a default one..."
    cat <<EOF > ExportOptions.plist
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>destination</key>
    <string>export</string>
    <key>method</key>
    <string>developer-id</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>teamID</key>
    <string>${TEAM_ID}</string>
</dict>
</plist>
EOF
fi

echo "📤 Exporting the archive..."
xcodebuild -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportOptionsPlist ExportOptions.plist \
    -exportPath "${EXPORT_PATH}" \
    -allowProvisioningUpdates

# Find the exported .app
EXPORTED_APP="${EXPORT_PATH}/${APP_NAME}"

if [ ! -d "${EXPORTED_APP}" ]; then
    echo "❌ Exported app not found at ${EXPORTED_APP}"
    exit 1
fi

echo "🔎 Verifying exported app signature..."
codesign --verify --deep --strict --verbose=2 "${EXPORTED_APP}"

# --- NEW: Notarize and Staple the .app itself BEFORE putting it in DMG ---
if [ -n "$APPLE_ID" ] && [ -n "$APPLE_PASSWORD" ]; then
    echo "🔐 Notarizing the .app bundle directly..."
    # Zip the app for notarization
    rm -f "${RESULT_DIR}/${PROJECT_NAME}_app.zip"
    /usr/bin/ditto -c -k --keepParent "${EXPORTED_APP}" "${RESULT_DIR}/${PROJECT_NAME}_app.zip"
    
    xcrun notarytool submit "${RESULT_DIR}/${PROJECT_NAME}_app.zip" \
        --apple-id "${APPLE_ID}" \
        --password "${APPLE_PASSWORD}" \
        --team-id "${TEAM_ID}" \
        --wait
    
    echo "🖋️ Stapling notarization ticket to the .app..."
    xcrun stapler staple "${EXPORTED_APP}"
    rm -f "${RESULT_DIR}/${PROJECT_NAME}_app.zip"
fi

# 4. Create DMG
echo "💿 Creating DMG..."
# Simple DMG creation using hdiutil
TMP_DMG_DIR="${RESULT_DIR}/dmg_tmp"
mkdir -p "${TMP_DMG_DIR}"
ditto "${EXPORTED_APP}" "${TMP_DMG_DIR}/${APP_NAME}"
codesign --verify --deep --strict "${TMP_DMG_DIR}/${APP_NAME}"
# Add a link to Applications folder
ln -s /Applications "${TMP_DMG_DIR}/Applications"

hdiutil create -volname "${PROJECT_NAME}" -srcfolder "${TMP_DMG_DIR}" -ov -format UDZO "${DMG_PATH}"
rm -rf "${TMP_DMG_DIR}"

echo "✍️ Signing DMG..."
codesign --force --timestamp --sign "${DEVELOPER_ID_APPLICATION}" "${DMG_PATH}"
codesign --verify --verbose=2 "${DMG_PATH}"

# 5. Notarize DMG (if credentials provided)
if [ -n "$APPLE_ID" ] && [ -n "$APPLE_PASSWORD" ]; then
    echo "🔐 Submitting DMG for notarization..."
    # Using notarytool (modern way)
    xcrun notarytool submit "${DMG_PATH}" \
        --apple-id "${APPLE_ID}" \
        --password "${APPLE_PASSWORD}" \
        --team-id "${TEAM_ID}" \
        --wait

    echo "🖋️ Stapling notarization ticket to DMG..."
    xcrun stapler staple "${DMG_PATH}"
    
    echo "✅ Notarization and stapling complete!"
else
    echo "⚠️ Notarization skipped because APPLE_ID and APPLE_PASSWORD are not set."
    echo "Please set them to ensure the DMG runs directly on other users' Macs."
fi

# 6. Generate Sparkle Appcast (Now automated)
if [ -x "${SPARKLE_BIN_PATH}/generate_appcast" ]; then
    # Try to find private key for signing
    PRIV_KEY="Sparkle/ed_priv.pem"
    SIGN_ARGS=""
    if [ -f "$PRIV_KEY" ]; then
        echo "🔑 Using private key at $PRIV_KEY for signing appcast..."
        # In Sparkle 2, generate_appcast can take the private key via environment variable
        export SPARKLE_EDID_PRIVATE_KEY=$(cat "$PRIV_KEY")
    fi

    if [ -n "$VERSION" ]; then
        DOWNLOAD_URL_PREFIX="https://github.com/chentao1006/sidey/releases/download/v${VERSION}/"
        echo "📡 Generating Sparkle appcast with prefix ${DOWNLOAD_URL_PREFIX} to project root..."
        "${SPARKLE_BIN_PATH}/generate_appcast" -o appcast.xml --maximum-versions 1 --download-url-prefix "${DOWNLOAD_URL_PREFIX}" "${RESULT_DIR}"
    else
        echo "📡 Generating Sparkle appcast to project root..."
        "${SPARKLE_BIN_PATH}/generate_appcast" -o appcast.xml --maximum-versions 1 "${RESULT_DIR}"
    fi
    echo "✅ appcast.xml generated in project root."
else
    echo "⚠️ Sparkle generate_appcast tool not found at ${SPARKLE_BIN_PATH}."
fi

echo "🎉 All done! Your DMG is at: ${DMG_PATH}"
