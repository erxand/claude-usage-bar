#!/bin/bash
# Builds "build/Claude Usage Bar.app". With --install, also puts it in /Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

name="Claude Usage Bar"
app="build/$name.app"

swift build -c release --product ClaudeUsageBar
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/ClaudeUsageBar" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
# Signed for this Mac only: enough to run what you built yourself.
codesign --force --sign - "$app"
echo "Built $app"

if [[ "${1:-}" == "--install" ]]; then
  installed="/Applications/$name.app"
  # Ask the running copy to quit, so that it can save a last settings change.
  osascript -e "if application \"$name\" is running then tell application \"$name\" to quit" || true
  for _ in {1..20}; do
    pgrep -f "$installed/Contents/MacOS/ClaudeUsageBar" >/dev/null || break
    sleep 0.25
  done
  rm -rf "$installed"
  cp -R "$app" "$installed"
  open "$installed"
  echo "Installed $installed"
fi
