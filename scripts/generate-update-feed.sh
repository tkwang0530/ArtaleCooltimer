#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: bash scripts/generate-update-feed.sh /path/to/Sparkle/bin /path/to/CooldownTimer-X.Y.Z-macOS-universal.zip" >&2
  exit 1
fi

TOOLS_DIR="$(cd "$1" && pwd)"
ARCHIVE="$2"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAME="$(basename "$ARCHIVE")"
[[ "$NAME" =~ ^CooldownTimer-([0-9]+\.[0-9]+\.[0-9]+)-macOS-universal\.zip$ ]] || exit 1
VERSION="${BASH_REMATCH[1]}"
DOWNLOADS="https://github.com/tkwang0530/ArtaleCooltimer/releases/download/v$VERSION/"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

cp "$ARCHIVE" "$WORK_DIR/$NAME"
"$TOOLS_DIR/generate_appcast" --account ArtaleCooltimer --maximum-deltas 0 \
  --download-url-prefix "$DOWNLOADS" "$WORK_DIR"
"$TOOLS_DIR/sign_update" --account ArtaleCooltimer --verify "$WORK_DIR/appcast.xml"
SIGNATURE="$(xmllint --xpath 'string(//enclosure/@*[local-name()="edSignature"])' "$WORK_DIR/appcast.xml")"
"$TOOLS_DIR/sign_update" --account ArtaleCooltimer --verify "$WORK_DIR/$NAME" "$SIGNATURE"
mkdir -p "$ROOT_DIR/updates"
cp "$WORK_DIR/appcast.xml" "$ROOT_DIR/updates/appcast.xml"
echo "Upload $NAME (and the matching DMG) to GitHub Release v$VERSION before pushing updates/appcast.xml."
