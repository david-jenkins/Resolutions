#!/bin/sh
# Builds build/Resolutions.app for Apple Silicon.
# Signs ad hoc by default; set SIGN_ID to a Developer ID to sign for distribution.
set -eu
cd "$(dirname "$0")"

APP=build/Resolutions.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

swiftc -O -swift-version 6 -target arm64-apple-macos13 \
	Sources/*.swift -o "$APP/Contents/MacOS/Resolutions"

codesign --force --options runtime --sign "${SIGN_ID:--}" "$APP"
echo "Built $APP"
