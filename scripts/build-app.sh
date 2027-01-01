#!/bin/bash
# Builds build/Lidless.app. Pass --install to copy it to /Applications and open it.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
app=build/Lidless.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp -R Resources "$app/Contents/"
cp .build/release/Lidless "$app/Contents/MacOS/"
cp scripts/Info.plist "$app/Contents/"
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$app"

if [[ "${1:-}" == "--install" ]]; then
    osascript -e 'if application id "com.mihaibold.lidless" is running then tell application id "com.mihaibold.lidless" to quit' 2>/dev/null || true
    rm -rf /Applications/Lidless.app
    cp -R "$app" /Applications/
    open /Applications/Lidless.app
fi
