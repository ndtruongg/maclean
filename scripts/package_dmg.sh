#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Maclean"
VERSION="${1:-1.0.0}"
BUILD_DIR="$PROJECT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DMG_STAGING="$BUILD_DIR/dmg-staging"
DMG_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}.dmg"
SHA_PATH="${DMG_PATH}.sha256"
SDK_PATH="/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"

if command -v xcrun >/dev/null 2>&1 && xcrun --show-sdk-path >/dev/null 2>&1; then
  SDK_PATH="$(xcrun --show-sdk-path)"
fi

SWIFTC_BIN="swiftc"
if ! command -v swiftc >/dev/null 2>&1 || ! swiftc --version >/dev/null 2>&1; then
  SWIFTC_BIN="/Library/Developer/CommandLineTools/usr/bin/swiftc"
fi

LIPO_BIN="lipo"
if ! command -v lipo >/dev/null 2>&1 || ! lipo -help >/dev/null 2>&1; then
  LIPO_BIN="/Library/Developer/CommandLineTools/usr/bin/lipo"
fi

SOURCES=()
while IFS= read -r file; do
  SOURCES+=("$file")
done < <(find "$PROJECT_DIR/Sources" -name '*.swift' | sort)

MODCACHE="/tmp/maclean-modcache"
mkdir -p "$MODCACHE" "$BUILD_DIR"

ARM_BIN="$BUILD_DIR/${APP_NAME}-arm64"
X86_BIN="$BUILD_DIR/${APP_NAME}-x86_64"

echo "1/4 Compiling arm64 (Apple Silicon)..."
CLANG_MODULE_CACHE_PATH="$MODCACHE" "$SWIFTC_BIN" \
  -O \
  -target arm64-apple-macosx14.0 \
  -sdk "$SDK_PATH" \
  -module-cache-path "$MODCACHE" \
  -framework SwiftUI \
  -framework AppKit \
  -framework QuickLookUI \
  -o "$ARM_BIN" \
  "${SOURCES[@]}"

echo "2/4 Compiling x86_64 (Intel)..."
UNIVERSAL_OK=true
if ! CLANG_MODULE_CACHE_PATH="$MODCACHE" "$SWIFTC_BIN" \
  -O \
  -target x86_64-apple-macosx14.0 \
  -sdk "$SDK_PATH" \
  -module-cache-path "$MODCACHE" \
  -framework SwiftUI \
  -framework AppKit \
  -framework QuickLookUI \
  -o "$X86_BIN" \
  "${SOURCES[@]}"; then
  echo "Warning: x86_64 compile failed; falling back to arm64-only binary."
  UNIVERSAL_OK=false
fi

echo "3/4 Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

if [[ "$UNIVERSAL_OK" == "true" ]]; then
  "$LIPO_BIN" -create "$ARM_BIN" "$X86_BIN" -output "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
  rm -f "$ARM_BIN" "$X86_BIN"
  echo "Created Universal Binary (arm64 + x86_64)."
else
  mv "$ARM_BIN" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
fi

cp "$PROJECT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
if [[ -f "$PROJECT_DIR/Resources/AppIcon.icns" ]]; then
  cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$PROJECT_DIR/Resources/AppIcon.png" ]]; then
  cp "$PROJECT_DIR/Resources/AppIcon.png" "$APP_BUNDLE/Contents/Resources/AppIcon.png"
fi

# Update version in bundled Info.plist
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_BUNDLE/Contents/Info.plist" || true

# Ad-hoc sign (free distribution)
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "4/4 Packaging compressed DMG ($DMG_PATH)..."
rm -rf "$DMG_STAGING" "$DMG_PATH" "$SHA_PATH"
mkdir -p "$DMG_STAGING"

cp -R "$APP_BUNDLE" "$DMG_STAGING/$APP_NAME.app"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$DMG_STAGING" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH"

rm -rf "$DMG_STAGING"

shasum -a 256 "$DMG_PATH" > "$SHA_PATH"

echo ""
echo "========================================="
echo "Release DMG ready!"
echo "  DMG:    $DMG_PATH"
echo "  SHA256: $(cat "$SHA_PATH")"
echo "  Arch:   $("$LIPO_BIN" -info "$APP_BUNDLE/Contents/MacOS/$APP_NAME")"
echo "========================================="
