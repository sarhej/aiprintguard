#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
swift build -c release --product AIPrintGuard
swift build -c release --product aiprintguard-cli
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="$ROOT/dist/AIPrintGuard.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/AIPrintGuard" "$APP/Contents/MacOS/AIPrintGuard"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
swift "$ROOT/Scripts/make-icon.swift" "$ROOT/Resources/AppIcon.iconset"
iconutil -c icns "$ROOT/Resources/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
cp "$APP/Contents/Resources/AppIcon.icns" "$ROOT/Resources/AppIcon.icns"
if [[ -d "$BIN_DIR/AIPrintGuard_AIPrintGuardEngine.bundle" ]]; then
  cp -R "$BIN_DIR/AIPrintGuard_AIPrintGuardEngine.bundle" "$APP/Contents/Resources/"
  cp -R "$BIN_DIR/AIPrintGuard_AIPrintGuardEngine.bundle" "$ROOT/dist/"
fi
mkdir -p "$ROOT/dist"
cp "$BIN_DIR/aiprintguard-cli" "$ROOT/dist/aiprintguard-cli"
chmod +x "$APP/Contents/MacOS/AIPrintGuard" "$ROOT/dist/aiprintguard-cli"
echo "Built $APP"
