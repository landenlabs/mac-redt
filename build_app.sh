#!/bin/bash
# Builds a release binary and packages it as a proper .app bundle, then
# installs it to /Applications (override with INSTALL_DIR=...).
# A .app bundle is needed for the Dock icon, folder drops on the icon,
# and for granting Full Disk Access in System Settings.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MacRedt"
VERSION=$(cat VERSION 2>/dev/null || echo "1.0.0")
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
APP_BUNDLE="$INSTALL_DIR/$APP_NAME.app"

echo "Building $APP_NAME release binary..."
swift build -c release --product "$APP_NAME"
BIN_DIR=$(swift build -c release --show-bin-path)

pkill -x "$APP_NAME" 2>/dev/null && sleep 0.5 || true

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "Packaging/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
sed "s/__VERSION__/$VERSION/g" Packaging/Info.plist > "$APP_BUNDLE/Contents/Info.plist"

codesign --force --deep --sign - "$APP_BUNDLE"

echo "Installed $APP_BUNDLE"
if [ "${NO_OPEN:-0}" != "1" ]; then
    open "$APP_BUNDLE"
fi
