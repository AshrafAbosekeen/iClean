#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="1.1.0"
APP_NAME="iClean.app"
BUILD_DIR="$ROOT_DIR/build"
APP_PATH="$BUILD_DIR/$APP_NAME"
PKG_PATH="$BUILD_DIR/iClean-$VERSION.pkg"
DMG_PATH="$BUILD_DIR/iClean-$VERSION.dmg"
DMG_STAGING="$BUILD_DIR/dmg_staging"

# Ensure the app bundle is freshly built
"$ROOT_DIR/scripts/build_app.sh"

# 1. Create macOS .pkg installer (installs into /Applications)
echo "Creating installer package: $PKG_PATH"
PKG_STAGING="$BUILD_DIR/pkg_staging"
rm -rf "$PKG_STAGING" "$PKG_PATH"
mkdir -p "$PKG_STAGING"
cp -R "$APP_PATH" "$PKG_STAGING/"
pkgbuild \
    --root "$PKG_STAGING" \
    --install-location "/Applications" \
    --identifier "com.iclean.app.pkg" \
    --version "$VERSION" \
    "$PKG_PATH"
rm -rf "$PKG_STAGING"

# 2. Create macOS .dmg disk image (drag-and-drop to Applications)
echo "Creating disk image: $DMG_PATH"
rm -rf "$DMG_STAGING" "$DMG_PATH"
mkdir -p "$DMG_STAGING"
cp -R "$APP_PATH" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "iClean $VERSION" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$DMG_STAGING"

# 3. Install into /Applications right away
echo "Installing $APP_NAME into /Applications..."
pkill -x iClean >/dev/null 2>&1 || true
rm -rf "/Applications/$APP_NAME"
cp -R "$APP_PATH" "/Applications/$APP_NAME"

echo "Done!"
echo "  Installed app: /Applications/$APP_NAME"
echo "  Setup PKG:     $PKG_PATH"
echo "  Setup DMG:     $DMG_PATH"
