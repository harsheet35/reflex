#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift build -c release
app="$PWD/.build/Reflex.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/Reflex "$app/Contents/MacOS/"
ditto .build/release/Reflex_Reflex.bundle "$app/Contents/Resources/Reflex_Reflex.bundle"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.harsheet35.Reflex</string>
<key>CFBundleExecutable</key><string>Reflex</string>
<key>CFBundleName</key><string>Reflex</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>2</string>
<key>NSMicrophoneUsageDescription</key><string>Transcribe a command on this Mac while you hold the microphone button.</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
open "$app"
