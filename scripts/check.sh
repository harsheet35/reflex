#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if [ "$(uname)" = Darwin ] && [ ! -f ThirdParty/Freefall/app/Package.swift ]; then git submodule update --init ThirdParty/Freefall; fi
node --test Tests/board.test.cjs
swift test
swift build -c release
