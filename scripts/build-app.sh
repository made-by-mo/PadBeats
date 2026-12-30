#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
APP_NAME="PadBeats"
BUILD_DIR="${REPO_ROOT}/build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
DMG_PATH="${BUILD_DIR}/${APP_NAME}.dmg"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RESOURCES_DIR="${CONTENTS}/Resources"

echo "==> Building ${APP_NAME} (release)..."
cd "${REPO_ROOT}"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/PadBeatsApp"
if [[ ! -f "${BIN_PATH}" ]]; then
    echo "Error: built binary not found at ${BIN_PATH}" >&2
    exit 1
fi

echo "==> Packaging ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}" "${DMG_PATH}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"
cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"

# Bundle Blender 3D rendered UI assets and macOS AppIcon
if [[ -d "${REPO_ROOT}/Assets/Rendered" ]]; then
    mkdir -p "${RESOURCES_DIR}/Rendered"
    for sub in HeroFrames TrackArt Ranks; do
        if [[ -d "${REPO_ROOT}/Assets/Rendered/${sub}" ]]; then
            cp -R "${REPO_ROOT}/Assets/Rendered/${sub}" "${RESOURCES_DIR}/Rendered/${sub}"
        fi
    done
    if [[ -f "${REPO_ROOT}/Assets/Rendered/AppIcon.icns" ]]; then
        cp "${REPO_ROOT}/Assets/Rendered/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
    fi
fi

cat > "${CONTENTS}/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>PadBeats</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.padbeats.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>PadBeats</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

if [[ -n "${APP_VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${APP_VERSION#v}" "${CONTENTS}/Info.plist"
fi

printf 'APPL????' > "${CONTENTS}/PkgInfo"

if [[ -n "${APPLE_SIGNING_IDENTITY:-}" ]]; then
    echo "==> Signing with Developer ID: ${APPLE_SIGNING_IDENTITY}"
    codesign --force --deep --options runtime --timestamp --sign "${APPLE_SIGNING_IDENTITY}" "${APP_BUNDLE}"
else
    echo "==> Signing ad-hoc (no APPLE_SIGNING_IDENTITY provided)"
    codesign --force --deep --sign - "${APP_BUNDLE}"
fi

codesign --verify --verbose "${APP_BUNDLE}"

echo "==> Packaging ${DMG_PATH}..."
STAGING_DIR="${BUILD_DIR}/dmg-staging"
rm -rf "${STAGING_DIR}"
mkdir -p "${STAGING_DIR}"
cp -R "${APP_BUNDLE}" "${STAGING_DIR}/"
ln -s /Applications "${STAGING_DIR}/Applications"

hdiutil create -volname "${APP_NAME}" -srcfolder "${STAGING_DIR}" -ov -format UDZO "${DMG_PATH}"
rm -rf "${STAGING_DIR}"

if [[ -n "${APPLE_SIGNING_IDENTITY:-}" && -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
    echo "==> Submitting for Apple Notarization"
    xcrun notarytool submit "${DMG_PATH}" --keychain-profile "${NOTARY_KEYCHAIN_PROFILE}" --wait
    xcrun stapler staple "${DMG_PATH}"
fi

(cd "${BUILD_DIR}" && shasum -a 256 "${APP_NAME}.dmg" | tee SHA256SUMS.txt)
echo "==> Done! App: ${APP_BUNDLE} | DMG: ${DMG_PATH}"
