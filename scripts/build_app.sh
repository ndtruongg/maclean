#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Maclean"
BUILD_DIR="$PROJECT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
SDK_PATH="/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"

if command -v xcrun >/dev/null 2>&1 && xcrun --show-sdk-path >/dev/null 2>&1; then
  SDK_PATH="$(xcrun --show-sdk-path)"
fi

SWIFTC_BIN="swiftc"
if ! command -v swiftc >/dev/null 2>&1 || ! swiftc --version >/dev/null 2>&1; then
  SWIFTC_BIN="/Library/Developer/CommandLineTools/usr/bin/swiftc"
fi

ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx14.0"

echo "Building $APP_NAME ($TARGET)..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

SOURCES=()
while IFS= read -r file; do
  SOURCES+=("$file")
done < <(find "$PROJECT_DIR/Sources" -name '*.swift' | sort)

MODCACHE="/tmp/maclean-modcache"
mkdir -p "$MODCACHE"

CLANG_MODULE_CACHE_PATH="$MODCACHE" "$SWIFTC_BIN" \
  -O \
  -target "$TARGET" \
  -sdk "$SDK_PATH" \
  -module-cache-path "$MODCACHE" \
  -framework SwiftUI \
  -framework AppKit \
  -framework QuickLookUI \
  -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME" \
  "${SOURCES[@]}"

cp "$PROJECT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
if [[ -f "$PROJECT_DIR/Resources/AppIcon.icns" ]]; then
  cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$PROJECT_DIR/Resources/AppIcon.png" ]]; then
  cp "$PROJECT_DIR/Resources/AppIcon.png" "$APP_BUNDLE/Contents/Resources/AppIcon.png"
fi

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_BUNDLE" || true
fi

touch "$APP_BUNDLE"

echo "Done! App bundle ready at:"
echo "  $APP_BUNDLE"
