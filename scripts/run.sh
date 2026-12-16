#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
name=Reflex
identifier=io.github.harsheet35.Reflex
case "${1:-}" in
    --studio) name="Reflex Studio"; identifier="$identifier.Studio" ;;
    --native) name="Reflex Native"; identifier="$identifier.Native" ;;
    --workflows) name="Reflex Workflows"; identifier="$identifier.Workflows" ;;
    --documents) name="Reflex Documents"; identifier="$identifier.Documents" ;;
    --actions) name="Reflex Actions"; identifier="$identifier.Actions" ;;
    --guide) name="Reflex Guide"; identifier="$identifier.Guide" ;;
    --routines) name="Reflex Routines"; identifier="$identifier.Routines" ;;
    --workspaces) name="Reflex Workspaces"; identifier="$identifier.Workspaces" ;;
    --desktop) name="Reflex Desktop"; identifier="$identifier.Desktop" ;;
    --preview) name="Reflex Quick Find"; identifier="$identifier.QuickFind" ;;
    "") ;;
    *) echo "Usage: $0 [--preview|--desktop|--workspaces|--routines|--guide|--actions|--documents|--workflows|--native|--studio]" >&2; exit 2 ;;
esac
if [ ! -f ThirdParty/Freefall/app/Package.swift ]; then git submodule update --init ThirdParty/Freefall; fi
if [ "${1:-}" = "--studio" ]; then
    if [ ! -x .build/brain/bin/python ]; then uv venv --python 3.12 .build/brain; fi
    uv pip install --python .build/brain/bin/python ./ThirdParty/Freefall
fi
swift build -c release -j 3
app="$PWD/.build/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
mkdir -p .build/Reflex.iconset
swift scripts/icon.swift
iconutil -c icns .build/Reflex.iconset -o "$app/Contents/Resources/Reflex.icns"
cp .build/release/Reflex "$app/Contents/MacOS/"
ditto .build/release/Reflex_Reflex.bundle "$app/Contents/Resources/Reflex_Reflex.bundle"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$identifier</string>
<key>CFBundleExecutable</key><string>Reflex</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Reflex.icns</string>
<key>CFBundleVersion</key><string>16</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSMicrophoneUsageDescription</key><string>Transcribe commands on this Mac when you activate the microphone.</string>
</dict></plist>
PLIST
cp LICENSE "$app/Contents/Resources/Reflex-LICENSE.txt"
cp ThirdParty/Freefall-LICENSE.txt "$app/Contents/Resources/"
if [ "${1:-}" = "--studio" ]; then cp scripts/session.py "$app/Contents/Resources/"; fi
codesign --force --sign - "$app"
if [ "${REFLEX_BUILD_ONLY:-0}" != 1 ]; then open "$app"; fi
