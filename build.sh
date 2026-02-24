#!/bin/bash
set -euo pipefail

APP_NAME="BrewPilot"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "Building ${APP_NAME}..."

# Create .app bundle structure
mkdir -p "${SCRIPT_DIR}/${APP_NAME}.app/Contents/MacOS"
mkdir -p "${SCRIPT_DIR}/${APP_NAME}.app/Contents/Resources"

# Compile
swiftc -parse-as-library -O -o "${SCRIPT_DIR}/${APP_NAME}.app/Contents/MacOS/${APP_NAME}" "${SCRIPT_DIR}/${APP_NAME}.swift"

# Write Info.plist
cat > "${SCRIPT_DIR}/${APP_NAME}.app/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>BrewPilot</string>
    <key>CFBundleIdentifier</key>
    <string>com.brewpilot.app</string>
    <key>CFBundleName</key>
    <string>BrewPilot</string>
    <key>CFBundleDisplayName</key>
    <string>BrewPilot</string>
    <key>CFBundleVersion</key>
    <string>0.1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
</dict>
</plist>
EOF

echo "Build complete: ${SCRIPT_DIR}/${APP_NAME}.app"
echo ""
echo "To run:"
echo "  open ${SCRIPT_DIR}/${APP_NAME}.app"
