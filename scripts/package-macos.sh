#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_NAME="CooldownTimer"
PROJECT_PATH="$ROOT_DIR/${PROJECT_NAME}.xcodeproj"
SCHEME="${SCHEME:-CooldownTimer}"
CONFIGURATION="${CONFIGURATION:-Release}"
MIN_MACOS="${MIN_MACOS:-13.0}"

DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build/package}"
DERIVED_DATA_PATH="$BUILD_DIR/DerivedData"

APP_NAME="${PROJECT_NAME}.app"
BUILT_APP="$DERIVED_DATA_PATH/Build/Products/$CONFIGURATION/$APP_NAME"
APP_OUT="$DIST_DIR/$APP_NAME"
ROOT_ZIP="${ROOT_ZIP:-$ROOT_DIR/${PROJECT_NAME}.zip}"
DMG_ROOT="$BUILD_DIR/dmg-root"

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "error: xcodebuild requires full Xcode. Install Xcode, or set DEVELOPER_DIR to Xcode.app/Contents/Developer." >&2
  exit 1
fi

rm -rf "$BUILD_DIR"
mkdir -p "$DIST_DIR" "$BUILD_DIR"

echo "Building $PROJECT_NAME ($CONFIGURATION, universal, macOS $MIN_MACOS+)..."
xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "generic/platform=macOS" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="${CODE_SIGN_IDENTITY:--}" \
  DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}" \
  MACOSX_DEPLOYMENT_TARGET="$MIN_MACOS" \
  ONLY_ACTIVE_ARCH=NO \
  clean build

if [[ ! -d "$BUILT_APP" ]]; then
  echo "error: build did not produce $BUILT_APP" >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$BUILT_APP/Contents/Info.plist")"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: unexpected app version: $VERSION" >&2
  exit 1
fi
ZIP_OUT="$DIST_DIR/${PROJECT_NAME}-${VERSION}-macOS-universal.zip"
DMG_OUT="$DIST_DIR/${PROJECT_NAME}-${VERSION}-macOS-universal.dmg"

xattr -cr "$BUILT_APP" 2>/dev/null || true

echo "Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "$BUILT_APP"

ARCHS="$(lipo -archs "$BUILT_APP/Contents/MacOS/$PROJECT_NAME")"
if [[ "$ARCHS" != *arm64* || "$ARCHS" != *x86_64* ]]; then
  echo "error: expected a universal binary with arm64 and x86_64, got: $ARCHS" >&2
  exit 1
fi

echo "Creating zip..."
ditto -c -k --norsrc --keepParent "$BUILT_APP" "$BUILD_DIR/$PROJECT_NAME.zip"

echo "Creating dmg..."
mkdir -p "$DMG_ROOT"
ditto --noextattr "$BUILT_APP" "$DMG_ROOT/$APP_NAME"
ln -s /Applications "$DMG_ROOT/Applications"
hdiutil create -volname "$PROJECT_NAME" -srcfolder "$DMG_ROOT" -ov -format UDZO "$DMG_OUT"
cp "$BUILD_DIR/$PROJECT_NAME.zip" "$ZIP_OUT"
cp "$ZIP_OUT" "$ROOT_ZIP"
rm -rf "$APP_OUT"
ditto --noextattr "$BUILT_APP" "$APP_OUT"
xattr -cr "$ZIP_OUT" "$ROOT_ZIP" "$DMG_OUT" 2>/dev/null || true
(
  cd "$DIST_DIR"
  shasum -a 256 "${DMG_OUT##*/}" "${ZIP_OUT##*/}" > SHA256SUMS.txt
  shasum -a 256 -c SHA256SUMS.txt
)

cat <<EOF

Done.
App: $APP_OUT
Zip: $ZIP_OUT
Zip for README link: $ROOT_ZIP
DMG: $DMG_OUT
Checksums: $DIST_DIR/SHA256SUMS.txt
Architectures: $ARCHS
EOF
