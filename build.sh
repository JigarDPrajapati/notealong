#!/bin/zsh
set -euo pipefail

APP_NAME="NoteAlong"
CONFIG="${1:-release}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT/build"
APP="$BUILD_DIR/$APP_NAME.app"

echo "==> Building ($CONFIG)"
swift build -c "$CONFIG"
BIN="$(swift build -c "$CONFIG" --show-bin-path)/$APP_NAME"

echo "==> Assembling bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/transcribe.py" "$APP/Contents/Resources/transcribe.py"
cp "$ROOT/Scripts/setup_venv.sh" "$APP/Contents/Resources/setup_venv.sh"

echo "==> Code signing (ad-hoc)"
codesign --force --deep -s - "$APP"

echo "==> Done: $APP"
