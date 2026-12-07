#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
xcodegen generate

xcodebuild -project WsprSync.xcodeproj -scheme WsprSync \
    -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project WsprSync.xcodeproj -scheme WsprSyncWatch \
    -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project WsprSync.xcodeproj -scheme WsprSyncMac \
    -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

cd WsprCore
xcodebuild -scheme WsprCore -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
