#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ ! -x dist/AIPrintGuard.app/Contents/MacOS/AIPrintGuard ]]; then
  echo "Run ./Scripts/build-app.sh first." >&2
  exit 1
fi
if [[ ! -f dist/aiprintguard-cli ]] || [[ ! -d dist/AIPrintGuard_AIPrintGuardEngine.bundle ]]; then
  echo "dist/ is missing CLI or engine bundle; run ./Scripts/build-app.sh." >&2
  exit 1
fi
ARCH="$(uname -m)"
OUT="dist/aiprintguard-macos-${ARCH}.tar.gz"
rm -f "$OUT"
tar czf "$OUT" -C dist AIPrintGuard.app aiprintguard-cli AIPrintGuard_AIPrintGuardEngine.bundle
echo "Wrote $OUT"
shasum -a 256 "$OUT"