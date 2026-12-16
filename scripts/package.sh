#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
REFLEX_BUILD_ONLY=1 ./scripts/run.sh --studio
stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Reflex Studio.app"
ditto ".build/Reflex Studio.app" "$app"
runtime="$app/Contents/Resources/runtime"
base=$(.build/brain/bin/python -I -c 'import sys; print(sys.base_prefix)')
[[ "$base" == */cpython-3.12.*-macos-aarch64-none ]] || { echo "Use uv-managed Python 3.12 on Apple Silicon."; exit 1; }
mkdir -p "$runtime/bin" "$runtime/lib"
cp -L "$base/bin/python3.12" "$runtime/bin/python3.12"
rsync -a --exclude=libpython3.12.dylib --exclude=site-packages --exclude=__pycache__ --exclude='*.pyc' "$base/lib/" "$runtime/lib/"
packages="$runtime/lib/python3.12/site-packages"
mkdir -p "$packages"
rsync -a --exclude='__pycache__' --exclude='*.pyc' --exclude='_virtualenv*' --exclude='direct_url.json' \
  --exclude='uv_*.json' .build/brain/lib/python3.12/site-packages/ "$packages/"
sed -i '' "s|$base|/usr/local|g" "$runtime/lib/python3.12/_sysconfigdata__darwin_darwin.py"
if find "$runtime" -type l -lname '/*' | grep -q . || grep -rlF "$HOME/" "$runtime" >/dev/null; then
  echo "Found a developer path in runtime. Check build inputs."; exit 1
fi
find "$runtime" -type f \( -name '*.so' -o -name '*.dylib' -o -name python3.12 \) -exec codesign -f -s - {} \; 2>"$stage/sign.log"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$runtime/bin/python3.12" -IB scripts/check_session.py
find "$runtime" -type d -name __pycache__ -prune -exec rm -rf {} +
codesign --verify --deep --strict "$app"
ln -s /Applications "$stage/Applications"
rm "$stage/sign.log"
hdiutil create -quiet -ov -format UDZO -volname "Reflex Studio" -srcfolder "$stage" .build/Reflex-Studio-arm64.dmg
hdiutil verify -quiet .build/Reflex-Studio-arm64.dmg
shasum -a 256 .build/Reflex-Studio-arm64.dmg
