#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
xcodegen generate

xcodebuild -project WsprNotes.xcodeproj -scheme WsprNotes \
    -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project WsprNotes.xcodeproj -scheme WsprNotesMac \
    -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

cd WsprCore
xcodebuild -scheme WsprCore -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
