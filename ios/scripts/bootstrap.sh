#!/usr/bin/env bash
# Bootstraps the Xcode project without installing anything globally:
# downloads XcodeGen into ios/.tools (gitignored) and generates
# LeagueMvp.xcodeproj. Requires an internet connection on first run.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

XCODEBIN=".tools/xcodegen/bin/xcodegen"

if [[ ! -x "$XCODEBIN" ]]; then
  echo "XcodeGen not found — downloading to .tools/ (project-local, no sudo)…"
  mkdir -p .tools
  curl -fL -o /tmp/xcodegen.zip \
    "https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip"
  rm -rf .tools/xcodegen
  unzip -q /tmp/xcodegen.zip -d .tools/xcodegen
  chmod +x "$XCODEBIN"
fi

"$XCODEBIN" generate --spec project.yml
echo "Done: LeagueMvp.xcodeproj generated. Open it in Xcode, or build headlessly:"
echo "  xcodebuild -project LeagueMvp.xcodeproj -scheme LeagueMvp -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build"
