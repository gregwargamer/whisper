#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DEV="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEV" == *CommandLineTools* ]] || [[ -z "$DEV" ]]; then
  echo "xcodebuild necessite Xcode (pas seulement les command line tools)." >&2
  echo "sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
  exit 1
fi
DERIVED="${ROOT}/.derived-xcode"
# compile puis lance l executable swiftui
xcodebuild -scheme WhisperMLX -destination "platform=macOS" -configuration Debug -derivedDataPath "$DERIVED" build
exec "${DERIVED}/Build/Products/Debug/WhisperMLX"
